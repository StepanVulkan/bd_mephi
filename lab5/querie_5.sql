SET search_path TO lab4, public;

WITH params AS (
    SELECT 6::bigint AS researcher_id
),
article_author AS (
    SELECT ra.article_id, e.fio
    FROM researcher_article ra
    JOIN researcher r ON r.id = ra.researcher_id
    JOIN employee   e ON e.id = r.employee_id
    UNION ALL
    SELECT eaa.article_id, ea.fio
    FROM external_author_article eaa
    JOIN external_author ea ON ea.id = eaa.external_author_id
),
activity AS (
    SELECT wt.name AS activity_type, w.name AS title, w.start_date,
           e.fio AS participants, d.name AS direction
    FROM params p
    JOIN work       w  ON w.executor_id = p.researcher_id
    JOIN work_type  wt ON wt.id = w.work_type_id
    JOIN direction  d  ON d.id  = w.direction_id
    JOIN researcher r  ON r.id  = w.executor_id
    JOIN employee   e  ON e.id  = r.employee_id
    UNION ALL
    SELECT 'статья', ar.title, c.conference_date,
           (SELECT string_agg(aa.fio, ', ' ORDER BY aa.fio)
            FROM article_author aa WHERE aa.article_id = ar.id),
           (SELECT string_agg(dd.name, ', ' ORDER BY dd.name)
            FROM direction_conference dc JOIN direction dd ON dd.id = dc.direction_id
            WHERE dc.conference_id = c.id)
    FROM params p
    JOIN researcher_article ra ON ra.researcher_id = p.researcher_id
    JOIN article    ar ON ar.id = ra.article_id
    JOIN conference c  ON c.id  = ar.conference_id
)
SELECT activity_type AS "Тип деятельности",
       title         AS "Название",
       start_date    AS "Дата начала",
       participants  AS "Участники",
       direction     AS "Направление",
       start_date - LAG(start_date) OVER (ORDER BY start_date, title) AS "Дней с предыдущей"
FROM activity
ORDER BY start_date, title;