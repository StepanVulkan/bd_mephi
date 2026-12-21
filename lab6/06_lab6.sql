BEGIN;

ALTER TABLE lab4.article ADD COLUMN work_id bigint REFERENCES lab4.work(id);

CREATE TABLE lab4.article_direction (
    article_id bigint REFERENCES lab4.article(id) ON DELETE CASCADE,
    direction_id bigint REFERENCES lab4.direction(id),
    PRIMARY KEY (article_id, direction_id)
);

INSERT INTO lab4.article_direction (article_id, direction_id)
SELECT a.id, dc.direction_id
FROM lab4.article a
JOIN lab4.direction_conference dc ON dc.conference_id = a.conference_id;

--триггер 1
CREATE FUNCTION lab4.check_article_work_date()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_start date; --начало работы
    v_date date; --дата конференции
BEGIN
    SELECT start_date INTO v_start FROM lab4.work WHERE id = NEW.work_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Укажите существующую работу. work_id = %', NEW.work_id
            USING ERRCODE = '23503'; --нарушение внешнего ключа
    END IF;
    SELECT conference_date INTO v_date FROM lab4.conference WHERE id = NEW.conference_id;
    IF NOT FOUND  THEN
        RAISE EXCEPTION 'Конференция % не найдена', NEW.conference_id USING ERRCODE = '23503';
    END IF;
    IF v_start > v_date THEN
        RAISE EXCEPTION 'Работа №% началась %, конференция проходит %',
            NEW.work_id, v_start, v_date USING ERRCODE = '23514'; --нарушение проверки
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER article_work_date
BEFORE INSERT OR UPDATE OF work_id, conference_id ON lab4.article
FOR EACH ROW EXECUTE FUNCTION lab4.check_article_work_date();

 
--триггер 2
CREATE FUNCTION lab4.check_diploma_duplicate()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_existing_id bigint; --номер существующей работы
BEGIN
    SELECT w.id INTO v_existing_id
    FROM lab4.work w
    WHERE w.executor_id = NEW.executor_id
      AND w.direction_id = NEW.direction_id
      AND w.work_type_id = NEW.work_type_id
      AND w.id IS DISTINCT FROM NEW.id
    ORDER BY w.id
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION
            'Диплом этого типа по данному направлению уже есть. Работа №%',
            v_existing_id
            USING ERRCODE = '23505';
    END IF;

    RETURN NEW;
END;
$$;

DO $$
DECLARE
    v_types bigint[];
    v_bad record;
BEGIN
	--проверка есть ли в справочнике эти типы
    SELECT array_agg(id ORDER BY id) INTO v_types
    FROM lab4.work_type
    WHERE name IN ('ВКР бакалавра', 'магистерская диссертация');

    IF cardinality(v_types) IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'В справочнике должны быть оба типа дипломов';
    END IF;

	--проверка есть ли уже конфликт в существующей бд
    SELECT array_agg(id ORDER BY id) AS ids INTO v_bad
    FROM lab4.work
    WHERE work_type_id = ANY(v_types)
    GROUP BY executor_id, direction_id, work_type_id
    HAVING count(*) > 1
    ORDER BY min(id)
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION 'Существующие работы % дублируют диплом по направлению',
            v_bad.ids;
    END IF;

    EXECUTE format( --делаем индексы уникальными в том числе для параллельных вставок
        'CREATE UNIQUE INDEX one_diploma_per_direction
         ON lab4.work (executor_id, direction_id, work_type_id)
         WHERE work_type_id IN (%s)',
        array_to_string(v_types, ', ')
    );

    EXECUTE format(
        'CREATE TRIGGER work_diploma_duplicate
         BEFORE INSERT OR UPDATE OF executor_id, direction_id, work_type_id ON lab4.work
         FOR EACH ROW
         WHEN (NEW.work_type_id IN (%s))
         EXECUTE FUNCTION lab4.check_diploma_duplicate()',
        array_to_string(v_types, ', ')
    );
END;
$$;


--процедура 1
CREATE PROCEDURE lab4.create_conference_with_mailing(
    IN p_name text,
    IN p_date date,
    IN p_location_id bigint,
    IN p_status text,
    IN p_is_paid boolean,
    IN p_previous_id bigint, --можно NULL если нет
    IN p_direction_ids bigint[],
    OUT conference_id bigint,
    OUT mailing jsonb
)
LANGUAGE plpgsql AS $$
DECLARE
    v_id bigint;
BEGIN
    IF p_name IS NULL OR btrim(p_name) = '' THEN
        RAISE EXCEPTION 'Укажите название конференции'
            USING ERRCODE = '22023';
    END IF;

    IF p_direction_ids IS NULL OR cardinality(p_direction_ids) = 0 THEN
        RAISE EXCEPTION 'Укажите хотя бы одно направление'
            USING ERRCODE = '22023';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM unnest(p_direction_ids) AS x(id)
        LEFT JOIN lab4.direction d ON d.id = x.id
        WHERE d.id IS NULL
    ) THEN
        RAISE EXCEPTION 'Список содержит неизвестное направление или NULL'
            USING ERRCODE = '23503';
    END IF;

    INSERT INTO lab4.conference
        (name, conference_date, location_id, status, is_paid, previous_conference_id)
    VALUES
        (p_name, p_date, p_location_id, p_status, p_is_paid, p_previous_id)
    RETURNING id INTO v_id;

    INSERT INTO lab4.direction_conference (conference_id, direction_id)
    SELECT v_id, x.id
    FROM (SELECT DISTINCT unnest(p_direction_ids) AS id) x;

    conference_id := v_id;

    SELECT COALESCE(
        jsonb_agg(
            jsonb_build_object('ФИО', e.fio, 'email', e.email, 'работа', w.name)
            ORDER BY e.fio, e.id, w.id
        ),
        '[]'::jsonb
    )
    INTO mailing
    FROM lab4.work w
    JOIN lab4.researcher r ON r.id = w.executor_id
    JOIN lab4.employee e ON e.id = r.employee_id
    WHERE w.direction_id = ANY(p_direction_ids); --равен любому из
END;
$$;


--процедура 2
CREATE PROCEDURE lab4.add_similar_article(
    IN p_title text, IN p_body text, IN p_language_id bigint,
    IN p_conference_id bigint, IN p_work_id bigint,
    IN p_researcher_ids bigint[], IN p_external_author_ids bigint[],
    IN p_source_title text, OUT article_id bigint
)
LANGUAGE plpgsql AS $$
DECLARE
    v_source_id bigint;
    v_source_count bigint;
    v_id bigint;
    v_directions bigint[];
BEGIN
    IF p_title IS NULL OR btrim(p_title) = '' THEN
        RAISE EXCEPTION 'Укажите название новой статьи' USING ERRCODE = '22023';
    END IF;
    IF COALESCE(cardinality(p_researcher_ids), 0)
       + COALESCE(cardinality(p_external_author_ids), 0) = 0 THEN
        RAISE EXCEPTION 'Укажите хотя бы одного автора' USING ERRCODE = '22023';
    END IF;

    SELECT count(*), min(a.id) INTO v_source_count, v_source_id
    FROM lab4.article a WHERE a.title = p_source_title;
    IF v_source_count <> 1 THEN
        RAISE EXCEPTION 'Название «%» должно находить ровно одну статью. Найдено: %',
            p_source_title, v_source_count USING ERRCODE = '22023';
    END IF;

    SELECT array_agg(ad.direction_id) INTO v_directions
    FROM lab4.article_direction ad WHERE ad.article_id = v_source_id;
    IF v_directions IS NULL THEN
        RAISE EXCEPTION 'У статьи №% нет направлений для копирования', v_source_id
            USING ERRCODE = '22023';
    END IF;

    INSERT INTO lab4.article (title, body_text, language_id, conference_id, work_id)
    VALUES (p_title, p_body, p_language_id, p_conference_id, p_work_id)
    RETURNING id INTO v_id;

    INSERT INTO lab4.article_direction (article_id, direction_id)
    SELECT v_id, unnest(v_directions);

    INSERT INTO lab4.researcher_article (article_id, researcher_id)
    SELECT v_id, x.id FROM (SELECT DISTINCT unnest(p_researcher_ids) AS id) x;

    INSERT INTO lab4.external_author_article (article_id, external_author_id)
    SELECT v_id, x.id FROM (SELECT DISTINCT unnest(p_external_author_ids) AS id) x;

    article_id := v_id;
END;
$$;

COMMIT;

--ROLLBACK;
