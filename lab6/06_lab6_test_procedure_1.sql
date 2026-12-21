BEGIN;

DO $$
DECLARE
    v_loc bigint;
    v_dir bigint;
    v_conf bigint;
    v_mail jsonb;
BEGIN
    SELECT id INTO STRICT v_loc FROM lab4.location ORDER BY id LIMIT 1;
    SELECT direction_id INTO STRICT v_dir FROM lab4.work ORDER BY id LIMIT 1;

    -- Повтор направления проверяет обработку массива с дубликатом.
    CALL lab4.create_conference_with_mailing('ЛР6: рассылка', CURRENT_DATE + 1,
        v_loc, 'местная', false, NULL, ARRAY[v_dir, v_dir], v_conf, v_mail);
    IF (SELECT count(*) FROM lab4.direction_conference WHERE conference_id = v_conf) <> 1 --для [v_dir, v_dir] одна связь
       OR jsonb_array_length(v_mail) IS DISTINCT FROM
          (SELECT count(*) FROM lab4.work WHERE direction_id = v_dir) THEN --элементов json = число работ по направлению
        RAISE EXCEPTION 'Тест провален: неверные связи или число строк рассылки';
    END IF;
    RAISE NOTICE 'OK: конференция №%, рассылка %', v_conf, v_mail;

	--отказ при пустом массиве
    BEGIN
        CALL lab4.create_conference_with_mailing('ЛР6: пустой список', CURRENT_DATE + 1,
            v_loc, 'местная', false, NULL, ARRAY[]::bigint[], v_conf, v_mail);
        RAISE EXCEPTION 'Тест провален: принят пустой список направлений';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Укажите хотя бы одно направление' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    BEGIN
        CALL lab4.create_conference_with_mailing('   ', CURRENT_DATE + 1,
            v_loc, 'местная', false, NULL, ARRAY[v_dir], v_conf, v_mail);
        RAISE EXCEPTION 'Тест провален: принято пустое название';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Укажите название конференции' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    BEGIN
        CALL lab4.create_conference_with_mailing('ЛР6: NULL вместо направлений', CURRENT_DATE + 1,
            v_loc, 'местная', false, NULL, NULL, v_conf, v_mail);
        RAISE EXCEPTION 'Тест провален: вместо массива принят NULL ';
    EXCEPTION WHEN invalid_parameter_value THEN
        IF SQLERRM <> 'Укажите хотя бы одно направление' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    BEGIN
        CALL lab4.create_conference_with_mailing('ЛР6: неизвестное направление', CURRENT_DATE + 1,
            v_loc, 'местная', false, NULL, ARRAY[v_dir, NULL::bigint], v_conf, v_mail);
        RAISE EXCEPTION 'Тест провален: некорректный элемент принят';
    EXCEPTION WHEN foreign_key_violation THEN
        IF SQLERRM <> 'Список содержит неизвестное направление или NULL' THEN RAISE; END IF;
        RAISE NOTICE 'OK: ожидаемый отказ. %', SQLERRM;
    END;

    CALL lab4.create_conference_with_mailing('ЛР6: обычная конференция', CURRENT_DATE + 1,
            v_loc, 'местная', false, NULL, ARRAY[v_dir], v_conf, v_mail);
    IF NOT EXISTS (SELECT 1 FROM lab4.direction_conference
                   WHERE conference_id = v_conf AND direction_id = v_dir)
       OR jsonb_array_length(v_mail) IS DISTINCT FROM
          (SELECT count(*) FROM lab4.work WHERE direction_id = v_dir) THEN
        RAISE EXCEPTION 'Тест провален: обычное создание конференции';
    END IF;
    RAISE NOTICE 'OK: обычная конференция №% создана', v_conf;
END;
$$;

ROLLBACK;
