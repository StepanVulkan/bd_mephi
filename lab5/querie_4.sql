SET search_path TO lab4, public;

WITH dir_articles AS (
    SELECT dc.direction_id, COUNT(DISTINCT ar.id) AS n_articles
    FROM direction_conference dc
    JOIN article ar ON ar.conference_id = dc.conference_id
    GROUP BY dc.direction_id
),
dir_conferences AS (
    SELECT direction_id, COUNT(*) AS n_conferences
    FROM direction_conference
    GROUP BY direction_id
),
dir_researchers AS (
    SELECT direction_id, COUNT(*) AS n_researchers
    FROM (SELECT id AS direction_id, head_researcher_id AS researcher_id FROM direction
          UNION
          SELECT direction_id, executor_id FROM work) t
    GROUP BY direction_id
),
next_conf AS (
    SELECT DISTINCT ON (dc.direction_id)
           dc.direction_id, c.name, c.conference_date
    FROM direction_conference dc
    JOIN conference c ON c.id = dc.conference_id
    WHERE c.conference_date > CURRENT_DATE
    ORDER BY dc.direction_id, c.conference_date, c.id
)
SELECT d.name AS "Направление",
       COALESCE(a.n_articles, 0)    AS "Статей",
       COALESCE(cf.n_conferences, 0) AS "Конференций",
       COALESCE(rs.n_researchers, 0) AS "Исследователей",
       COALESCE(to_char(nc.conference_date, 'DD.MM.YYYY') || ' — ' || nc.name, 'нет')
           AS "Ближайшая конференция"
FROM direction d
LEFT JOIN dir_articles    a  ON a.direction_id  = d.id
LEFT JOIN dir_conferences cf ON cf.direction_id = d.id
LEFT JOIN dir_researchers rs ON rs.direction_id = d.id
LEFT JOIN next_conf       nc ON nc.direction_id = d.id
ORDER BY d.id;