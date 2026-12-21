BEGIN;

DO $$
DECLARE
    v_executor bigint;
    v_direction bigint;
    v_type bigint;
    v_work bigint;
BEGIN
    -- Ищем тройку, для которой диплома пока нет.
    SELECT r.id, d.id, t.id INTO STRICT v_executor, v_direction, v_type
    FROM lab4.researcher r
    CROSS JOIN lab4.direction d
    CROSS JOIN lab4.work_type t
    WHERE t.name = 'ВКР бакалавра'
      AND NOT EXISTS (
          SELECT 1 FROM lab4.work w
          WHERE (w.executor_id, w.direction_id, w.work_type_id) = (r.id, d.id, t.id)
      )
    ORDER BY r.id, d.id LIMIT 1;

	--добавляем новый диплом
    INSERT INTO lab4.work (name, executor_id, direction_id, work_type_id, start_date, result)
    VALUES ('ЛР6: первый диплом', v_executor, v_direction, v_type, CURRENT_DATE, 'тест')
    RETURNING id INTO v_work;
    RAISE NOTICE 'OK: первая работа №% добавлена', v_work;

    BEGIN
        INSERT INTO lab4.work (name, executor_id, direction_id, work_type_id, start_date, result)
        VALUES ('ЛР6: первая строка пакета', v_executor, v_direction,
                (SELECT id FROM lab4.work_type WHERE name = 'УИР'), CURRENT_DATE, 'тест'),
               ('ЛР6: повтор диплома', v_executor, v_direction, v_type, CURRENT_DATE, 'тест');
        RAISE EXCEPTION 'Тест провален: повторный диплом допущен';
    EXCEPTION WHEN unique_violation THEN --код 23505
        IF SQLERRM <> format('Диплом этого типа по данному направлению уже есть. Работа №%s', v_work) THEN
            RAISE;
        END IF;
        RAISE NOTICE 'OK: отказ во второй строке отклонил пакет. %', SQLERRM;
    END;
END;
$$;

COMMIT;
-- ROLLBACK;
