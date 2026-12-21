SET search_path TO lab4, public;

WITH cites AS (
    SELECT cited_article_id AS article_id, COUNT(*) AS n_cites
    FROM citation
    GROUP BY cited_article_id
),
article_size AS (
    SELECT article_id, SUM(n) AS n_authors
    FROM (SELECT article_id, COUNT(*) AS n FROM researcher_article GROUP BY article_id
          UNION ALL
          SELECT article_id, COUNT(*) FROM external_author_article GROUP BY article_id) t
    GROUP BY article_id
),
ranked AS (
    SELECT ra.researcher_id, ar.id AS article_id, c.conference_date,
           COALESCE(ci.n_cites, 0) AS n_cites,
           sz.n_authors,
           ROW_NUMBER() OVER (PARTITION BY ra.researcher_id
                              ORDER BY COALESCE(ci.n_cites, 0) DESC, ar.id) AS rn
    FROM researcher_article ra
    JOIN article      ar ON ar.id = ra.article_id
    JOIN conference   c  ON c.id  = ar.conference_id
    JOIN article_size sz ON sz.article_id = ar.id
    LEFT JOIN cites   ci ON ci.article_id = ar.id
)
SELECT DENSE_RANK() OVER (ORDER BY COALESCE(MAX(k.rn) FILTER (WHERE k.n_cites >= k.rn), 0) DESC) AS "Место",
       e.fio AS "Исследователь",
       COUNT(k.article_id) AS "Статей",
       MAX(k.conference_date) AS "Последняя статья",
       COALESCE(MAX(k.rn) FILTER (WHERE k.n_cites >= k.rn), 0) AS "Индекс Хирша",
       ROUND(100.0 * COUNT(k.article_id) FILTER (WHERE k.n_authors = 1)
             / NULLIF(COUNT(k.article_id), 0), 1) AS "% без соавторов"
FROM researcher r
JOIN employee e ON e.id = r.employee_id
LEFT JOIN ranked k ON k.researcher_id = r.id
GROUP BY r.id, e.fio
ORDER BY "Место", "Статей" DESC, e.fio;