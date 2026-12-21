BEGIN;

DO $$
DECLARE
    src lab4.article%ROWTYPE;
    w lab4.work%ROWTYPE;
    v_article bigint;
    v_early_conference bigint;
    v_fixture_title text := 'ЛР6: источник ' || gen_random_uuid()::text;
BEGIN
    -- Берём статью с направлениями и работу, подходящую по дате конференции.
    SELECT a.* INTO STRICT src
    FROM lab4.article a
    JOIN lab4.conference c ON c.id = a.conference_id
    WHERE EXISTS (SELECT 1 FROM lab4.article_direction ad WHERE ad.article_id = a.id) --есть направления
      AND EXISTS (SELECT 1 FROM lab4.work x WHERE x.start_date <= c.conference_date) --подходит по дате
      AND (SELECT count(*) FROM lab4.article x WHERE x.title = a.title) = 1 --есть 1 статья с таким названием
    ORDER BY a.id LIMIT 1;

    SELECT x.* INTO STRICT w
    FROM lab4.work x
    JOIN lab4.conference c ON c.id = src.conference_id
    WHERE x.start_date <= c.conference_date
    ORDER BY x.id LIMIT 1;

    CALL lab4.add_similar_article('ЛР6: похожая статья', NULL, src.language_id,
        src.conference_id, w.id, ARRAY[w.executor_id, w.executor_id],
        NULL, src.title, v_article);

	--два массива направлений 
    IF (SELECT array_agg(direction_id ORDER BY direction_id)
        FROM lab4.article_direction WHERE article_id = v_article)
       IS DISTINCT FROM --различаются ли
       (SELECT array_agg(direction_id ORDER BY direction_id)
        FROM lab4.article_direction WHERE article_id = src.id)
       OR (SELECT count(*) FROM lab4.researcher_article WHERE article_id = v_article) <> 1 THEN --одна связь исслед
        RAISE EXCEPTION 'Тест провален: неверно скопированы направления или автор';
    END IF;
    RAISE NOTICE 'OK: статья №% получила направления статьи №%, повтор автора убран',
        v_article, src.id;

    BEGIN
        CALL lab4.add_similar_article('ЛР6: без исходной статьи', NULL, src.language_id,
            src.conference_id, w.id, ARRAY[w.executor_id], NULL, NULL, v_article);
        RAISE EXCEPTION 'Тест провален: отсутствующий источник принят';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM NOT LIKE 'Название «%» должно находить ровно одну статью. Найдено: 0' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    BEGIN
        CALL lab4.add_similar_article('   ', NULL, src.language_id,
            src.conference_id, w.id, ARRAY[w.executor_id], NULL, src.title, v_article);
        RAISE EXCEPTION 'Тест провален: пустое название принято';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Укажите название новой статьи' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    BEGIN
        CALL lab4.add_similar_article('ЛР6: тест отказа', NULL, src.language_id,
            src.conference_id, w.id, ARRAY[]::bigint[], NULL, src.title, v_article);
        RAISE EXCEPTION 'Тест провален: статья без авторов принята';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Укажите хотя бы одного автора' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    INSERT INTO lab4.article (title, language_id, conference_id, work_id)
    VALUES (v_fixture_title, src.language_id, src.conference_id, w.id);

    BEGIN
        CALL lab4.add_similar_article('ЛР6: тест отказа', NULL, src.language_id,
            src.conference_id, w.id, ARRAY[w.executor_id], NULL, v_fixture_title, v_article);
        RAISE EXCEPTION 'Тест провален: источник без направлений принят';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM NOT LIKE 'У статьи №% нет направлений для копирования' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    INSERT INTO lab4.article (title, language_id, conference_id, work_id)
    VALUES (v_fixture_title, src.language_id, src.conference_id, w.id);

    BEGIN
        CALL lab4.add_similar_article('ЛР6: тест отказа', NULL, src.language_id,
            src.conference_id, w.id, ARRAY[w.executor_id], NULL, v_fixture_title, v_article);
        RAISE EXCEPTION 'Тест провален: неоднозначный источник принят';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM NOT LIKE 'Название «%» должно находить ровно одну статью. Найдено: 2' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    BEGIN
        CALL lab4.add_similar_article('ЛР6: тест отказа', NULL, src.language_id,
            src.conference_id, NULL, ARRAY[w.executor_id], NULL, src.title, v_article);
        RAISE EXCEPTION 'Тест провален: статья без работы принята';
    EXCEPTION WHEN foreign_key_violation THEN
        IF SQLERRM NOT LIKE 'Укажите существующую работу. work_id = %' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    BEGIN
        CALL lab4.add_similar_article('ЛР6: тест отказа', NULL, src.language_id,
            NULL, w.id, ARRAY[w.executor_id], NULL, src.title, v_article);
        RAISE EXCEPTION 'Тест провален: статья без конференции принята';
    EXCEPTION WHEN foreign_key_violation THEN
        IF SQLERRM NOT LIKE 'Конференция % не найдена' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    INSERT INTO lab4.conference (name, conference_date, location_id, status)
    SELECT 'ЛР6: ранняя конференция', w.start_date - 1, location_id, status
    FROM lab4.conference WHERE id = src.conference_id
    RETURNING id INTO v_early_conference;

    BEGIN
        CALL lab4.add_similar_article('ЛР6: тест отказа', NULL, src.language_id,
            v_early_conference, w.id, ARRAY[w.executor_id], NULL, src.title, v_article);
        RAISE EXCEPTION 'Тест провален: статья с поздней работой принята';
    EXCEPTION WHEN check_violation THEN
        IF SQLERRM NOT LIKE 'Работа №% началась %, конференция проходит %' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    CALL lab4.add_similar_article('ЛР6: обычная статья', NULL, src.language_id,
            src.conference_id, w.id, ARRAY[w.executor_id], NULL, src.title, v_article);
    IF NOT EXISTS (SELECT 1 FROM lab4.researcher_article
                   WHERE article_id = v_article AND researcher_id = w.executor_id)
       OR (SELECT array_agg(direction_id ORDER BY direction_id)
           FROM lab4.article_direction WHERE article_id = v_article)
          IS DISTINCT FROM
          (SELECT array_agg(direction_id ORDER BY direction_id)
           FROM lab4.article_direction WHERE article_id = src.id) THEN
        RAISE EXCEPTION 'Тест провален: обычное создание статьи';
    END IF;
    RAISE NOTICE 'OK: обычная статья №% создана', v_article;
END;
$$;

ROLLBACK;
