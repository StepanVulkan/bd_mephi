SET search_path TO lab4, public;

WITH article_author AS (
    SELECT article_id, 'r' || researcher_id AS author_key FROM researcher_article
    UNION ALL
    SELECT article_id, 'e' || external_author_id FROM external_author_article
),
article_size AS (
    SELECT ar.id AS article_id, ar.conference_id, COUNT(aa.author_key) AS n_authors
    FROM article ar
    LEFT JOIN article_author aa ON aa.article_id = ar.id
    GROUP BY ar.id, ar.conference_id
),
conf_stat AS (
    SELECT c.id,
           COUNT(s.article_id)                                     AS n_articles,
           COUNT(s.article_id) FILTER (WHERE s.n_authors = 1)          AS n_solo,
           COUNT(s.article_id) FILTER (WHERE s.n_authors BETWEEN 2 AND 4) AS n_2_4,
           COUNT(s.article_id) FILTER (WHERE s.n_authors >= 5)         AS n_5plus
    FROM conference c
    LEFT JOIN article_size s ON s.conference_id = c.id
    GROUP BY c.id
)
SELECT c.name AS "Конференция",
       c.conference_date AS "Дата",
       CASE WHEN c.previous_conference_id IS NOT NULL
              OR EXISTS (SELECT 1 FROM conference nx WHERE nx.previous_conference_id = c.id)
            THEN 'да' ELSE 'нет' END AS "Периодическая",
       cs.n_articles AS "Статей",
       (SELECT COUNT(DISTINCT aa.author_key)
        FROM article ar JOIN article_author aa ON aa.article_id = ar.id
        WHERE ar.conference_id = c.id) AS "Уникальных авторов",
       cs.n_solo  AS "1 автор",
       cs.n_2_4   AS "2-4 автора",
       cs.n_5plus AS "5+ авторов",
       CASE WHEN c.conference_date > CURRENT_DATE THEN 'будет проходить'
            WHEN c.conference_date = CURRENT_DATE THEN 'проводится'
            ELSE 'прошла' END AS "Статус",
       (SELECT string_agg(d.name, ', ' ORDER BY d.name)
        FROM direction_conference dc JOIN direction d ON d.id = dc.direction_id
        WHERE dc.conference_id = c.id) AS "Направления",
       ROUND(AVG(cs.n_articles) OVER (ORDER BY c.conference_date, c.id
                                      ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2)
           AS "Скользящее среднее статей (3 конф.)"
FROM conference c
JOIN conf_stat cs ON cs.id = c.id
ORDER BY c.conference_date, c.id;