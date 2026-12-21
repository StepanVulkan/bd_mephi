SET search_path TO lab4, public;

WITH article_author AS (
    SELECT ra.article_id, 'r' || r.id AS author_key, e.fio, 'НИЯУ МИФИ' AS org
    FROM researcher_article ra
    JOIN researcher r ON r.id = ra.researcher_id
    JOIN employee   e ON e.id = r.employee_id
    UNION ALL
    SELECT eaa.article_id, 'e' || ea.id, ea.fio, ea.organization
    FROM external_author_article eaa
    JOIN external_author ea ON ea.id = eaa.external_author_id
),
pair_article AS (
    SELECT a1.author_key AS key1, a1.fio AS fio1, a1.org AS org1,
           a2.author_key AS key2, a2.fio AS fio2, a2.org AS org2,
           ar.id AS article_id, ar.title, c.conference_date,
           ROW_NUMBER() OVER (PARTITION BY a1.author_key, a2.author_key
                              ORDER BY c.conference_date DESC, ar.id DESC) AS rn
    FROM article_author a1
    JOIN article_author a2 ON a2.article_id = a1.article_id AND a1.author_key < a2.author_key
    JOIN article    ar ON ar.id = a1.article_id
    JOIN conference c  ON c.id  = ar.conference_id
),
pair_once AS (
    SELECT key1, fio1, org1, key2, fio2, org2,
           COUNT(*) AS joint_articles,
           MAX(article_id) FILTER (WHERE rn = 1) AS last_article_id
    FROM pair_article
    GROUP BY key1, fio1, org1, key2, fio2, org2
    HAVING COUNT(*) >= 1
)
SELECT p.fio1 AS "Соавтор 1",
       p.fio2 AS "Соавтор 2",
       p.joint_articles AS "Совместных статей",
       la.title || ' (' || to_char(lc.conference_date, 'DD.MM.YYYY') || ')' AS "Последняя совместная статья",
       COALESCE((SELECT string_agg(o.fio, ', ' ORDER BY o.fio)
                 FROM article_author o
                 WHERE o.article_id = p.last_article_id
                   AND o.author_key NOT IN (p.key1, p.key2)), '—') AS "Другие соавторы",
       CASE WHEN p.org1 = p.org2 THEN 'работают вместе' ELSE 'работают не вместе' END AS "Место работы",
       CASE WHEN EXISTS (SELECT 1
                         FROM article_author x
                         LEFT JOIN article_author y ON y.article_id = x.article_id AND y.author_key = p.key2
                         WHERE x.author_key = p.key1 AND y.article_id IS NULL)
            THEN 'есть' ELSE 'нет' END AS "У 1 статьи без 2",
       CASE WHEN EXISTS (SELECT 1
                         FROM article_author x
                         LEFT JOIN article_author y ON y.article_id = x.article_id AND y.author_key = p.key1
                         WHERE x.author_key = p.key2 AND y.article_id IS NULL)
            THEN 'есть' ELSE 'нет' END AS "У 2 статьи без 1"
FROM pair_once p
JOIN article    la ON la.id = p.last_article_id
JOIN conference lc ON lc.id = la.conference_id
ORDER BY p.joint_articles DESC, p.fio1, p.fio2;