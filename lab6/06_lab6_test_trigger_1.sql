BEGIN;

DO $$
DECLARE
    w lab4.work%ROWTYPE;
    c bigint; --тестовая конфа
    lang bigint; --id языка
BEGIN
    SELECT * INTO STRICT w FROM lab4.work ORDER BY id LIMIT 1;
    SELECT id INTO STRICT lang FROM lab4.language ORDER BY id LIMIT 1;

    INSERT INTO lab4.conference (name, conference_date, location_id, status)
    SELECT 'ЛР6: проверка дат', w.start_date + 1, id, 'местная'
    FROM lab4.location ORDER BY id LIMIT 1
    RETURNING id INTO STRICT c;

    INSERT INTO lab4.article (title, language_id, conference_id, work_id)
    VALUES ('ЛР6: работа началась раньше', lang, c, w.id);
    RAISE NOTICE 'OK: начало работы раньше конференции';

    UPDATE lab4.conference SET conference_date = w.start_date WHERE id = c;
    INSERT INTO lab4.article (title, language_id, conference_id, work_id)
    VALUES ('ЛР6: равные даты', lang, c, w.id);
    RAISE NOTICE 'OK: равные даты допустимы';

    BEGIN
        UPDATE lab4.conference SET conference_date = w.start_date - 1 WHERE id = c;
        INSERT INTO lab4.article (title, language_id, conference_id, work_id)
        VALUES ('ЛР6: работа началась позже', lang, c, w.id);
        RAISE EXCEPTION 'Тест провален: поздняя работа допущена';
    EXCEPTION WHEN check_violation THEN
        IF SQLERRM NOT LIKE 'Работа №% началась %, конференция проходит %' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;
END;
$$;

ROLLBACK;
