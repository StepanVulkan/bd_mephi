# generate_data.py | ЛР4 вар.37 | тестовые данные для lab4_db
# Обычно вызывается из run.bat; вручную — только после применения 01_schema.sql и 02_seed.sql.
# Использование: python generate_data.py [масштаб]
#   масштаб 1 (по умолчанию) — ~20 исследователей, удобно смотреть глазами;
#   масштаб 50+ — тысячи строк, нужно для ЛР5 (оконные функции) и ЛР7 (индексы, EXPLAIN).
import os, sys, random
from datetime import date, datetime, timedelta
import psycopg2
from faker import Faker

# Параметры подключения берутся из переменных окружения (их выставляет run.bat),
# значения справа — на случай ручного запуска.
DB = {"host": os.getenv("PGHOST", "localhost"), "port": os.getenv("PGPORT", "5432"),
      "dbname": os.getenv("PGDATABASE", "lab4_db"), "user": os.getenv("PGUSER", "postgres"),
      "password": os.getenv("PGPASSWORD", "12345")}

fake = Faker('ru_RU')
random.seed(42)   # воспроизводимость: одинаковые данные при каждом запуске
Faker.seed(42)    # у Faker свой генератор, random.seed на него не влияет

S = int(sys.argv[1]) if len(sys.argv) > 1 else 1   # множитель объёма данных

# Чистим ТОЛЬКО не-справочные таблицы (справочники role/title/.../location не трогаем)
CLEAN = ["activity_log", "citation", "article_indexing_db", "direction_event",
         "researcher_event", "external_author_article", "researcher_article",
         "researcher_conference", "direction_conference", "employee_role",
         "payment_document", "currency_rate", "external_author", "article",
         "work", "event", "conference", "direction", "researcher", "employee"]

# Значения CHECK — кириллицей, строго как в 01_schema.sql
GENDER  = ['мужской', 'женский']
ACC     = ['активный', 'заблокирован']
RSTATUS = ['сотрудник', 'аспирант', 'магистрант', 'бакалавр', 'специалист', 'лицеист']
CSTATUS = ['местная', 'всероссийская', 'международная']
EFFECT  = ['позитивный', 'негативный']
PURPOSE = ['участие', 'поездка']
ACTTYPE = ['создание', 'изменение', 'удаление', 'подтверждение']
# организации сторонних авторов: небольшой набор, чтобы были совпадения ("работают вместе" в ЛР5)
ORGS    = ['НИЯУ МИФИ', 'МГУ им. М.В. Ломоносова', 'МФТИ', 'НИУ ВШЭ', 'ИТМО', 'СПбГУ']

def txt(n):  # faker.text может содержать \n — режем в одну строку
    return fake.text(n).replace('\n', ' ').strip()

def fio(gender):  # fake.name() пишет ФИО в разном порядке и без связи с полом — собираем сами
    if gender == 'мужской':
        return f"{fake.last_name_male()} {fake.first_name_male()} {fake.middle_name_male()}"
    return f"{fake.last_name_female()} {fake.first_name_female()} {fake.middle_name_female()}"

def ids(cur, table):
    cur.execute(f"SELECT id FROM lab4.{table} ORDER BY id")
    return [r[0] for r in cur.fetchall()]

def main():
    conn = psycopg2.connect(**DB)
    conn.set_client_encoding('UTF8')
    conn.autocommit = False
    try:
        with conn.cursor() as cur:
            cur.execute("TRUNCATE lab4." + ", lab4.".join(CLEAN) + " RESTART IDENTITY CASCADE")

            # страховка: справочники должны прийти из 02_seed.sql
            role = ids(cur, 'role')
            if not role:
                print("ERROR: справочники пусты. Сначала запусти run.bat (он применит 02_seed.sql).")
                sys.exit(1)
            title  = ids(cur, 'title');   lang   = ids(cur, 'language')
            etype  = ids(cur, 'event_type'); wtype = ids(cur, 'work_type')
            idxdb  = ids(cur, 'indexing_db'); loc  = ids(cur, 'location')
            curr   = ids(cur, 'currency')          # 1=RUB,2=USD,3=EUR,4=CNY (порядок сида)
            rub, quotes = curr[0], curr[1:]

            # --- курсы: 366 дат x пары валют (RUB/USD, RUB/EUR, RUB/CNY) ---
            # год назад — чтобы у любого платежа был курс на дату платежа
            rate_by_day = {}  # (дата, quote_currency_id) -> rate_id; валюта платежа = quote
            base_rate = dict(zip(quotes, [92.5, 100.2, 12.8]))   # USD, EUR, CNY — как в 02_seed.sql
            today = date.today()
            for back in range(366):
                d = today - timedelta(days=back)
                for q in quotes:
                    cur.execute("""INSERT INTO lab4.currency_rate
                                   (base_currency_id, quote_currency_id, rate_date, rate)
                                   VALUES (%s,%s,%s,%s)
                                   ON CONFLICT DO NOTHING RETURNING id""",
                                (rub, q, d, round(base_rate[q] * random.uniform(0.95, 1.05), 6)))
                    r = cur.fetchone()
                    if r: rate_by_day[(d, q)] = r[0]

            # --- сотрудники + исследователи (1:1) ---
            emp, res = [], []
            for i in range(1, 20*S + 1):
                g = random.choice(GENDER)
                cur.execute("""INSERT INTO lab4.employee
                               (uniq_number, fio, gender, email, position, login, password, account_status)
                               VALUES (%s,%s,%s,%s,%s,%s,%s,%s) RETURNING id""",
                            (f"EMP-{i:04d}", fio(g), g,
                             f"user{i}@mephi.ru", fake.job(), f"login{i}",
                             "hash_" + str(i), random.choices(ACC, [0.9, 0.1])[0]))
                e = cur.fetchone()[0]; emp.append(e)
                cur.execute("""INSERT INTO lab4.researcher
                               (employee_id, title_id, status, rating)
                               VALUES (%s,%s,%s,%s) RETURNING id""",
                            (e, random.choice(title + [None]), random.choice(RSTATUS),
                             round(random.uniform(0, 100), 2)))
                res.append(cur.fetchone()[0])
            for rid in res[3:]:   # рекурсии: руководитель / завербовавший
                sup = random.choice([x for x in res if x != rid])
                rec = random.choice([x for x in res if x != rid])
                cur.execute("UPDATE lab4.researcher SET supervisor_id=%s, recruiter_id=%s WHERE id=%s",
                            (sup, rec, rid))

            # --- направления (+ родитель апдейтом) ---
            dirs = []
            for i in range(1, 8*S + 1):
                cur.execute("""INSERT INTO lab4.direction
                               (name, work_description, head_researcher_id)
                               VALUES (%s,%s,%s) RETURNING id""",
                            (f"Направление {i}", txt(80), random.choice(res)))
                dirs.append(cur.fetchone()[0])
            for i, d in enumerate(dirs[2:], 2):
                cur.execute("UPDATE lab4.direction SET parent_id=%s WHERE id=%s", (dirs[i-2], d))

            # --- конференции (+ previous апдейтом) ---
            confs = []
            for i in range(1, 12*S + 1):
                cur.execute("""INSERT INTO lab4.conference
                               (name, conference_date, location_id, status, is_paid)
                               VALUES (%s,%s,%s,%s,%s) RETURNING id""",
                            (f"Конференция {i}", today - timedelta(days=random.randint(-180, 270)),
                             random.choice(loc), random.choice(CSTATUS), random.choice([True, False])))
                confs.append(cur.fetchone()[0])
            for i, c in enumerate(confs[1:], 1):
                if random.random() < 0.5:
                    cur.execute("UPDATE lab4.conference SET previous_conference_id=%s WHERE id=%s",
                                (confs[i-1], c))

            # --- события ---
            evs = []
            for i in range(1, 8*S + 1):
                cur.execute("""INSERT INTO lab4.event
                               (name, event_type_id, location_id, organizer, description, event_date, effect)
                               VALUES (%s,%s,%s,%s,%s,%s,%s) RETURNING id""",
                            (f"Событие {i}", random.choice(etype), random.choice(loc),
                             fake.company(), txt(120),
                             today - timedelta(days=random.randint(0, 365)), random.choice(EFFECT)))
                evs.append(cur.fetchone()[0])

            # --- работы ---
            for i in range(1, 20*S + 1):
                st =today - timedelta(days=random.randint(100, 1000))
                en = st + timedelta(days=random.randint(30, 365))
                cur.execute("""INSERT INTO lab4.work
                               (name, work_type_id, direction_id, executor_id, start_date, end_date, language_id, result)
                               VALUES (%s,%s,%s,%s,%s,%s,%s,%s)""",
                            (f"Работа {i}", random.choice(wtype), random.choice(dirs),
                             random.choice(res), st, en if random.random() < 0.8 else None,
                             random.choice(lang), txt(150)))

            # --- статьи + авторы(исслед)/индексация ---
            arts = []
            for i in range(1, 15*S + 1):
                cur.execute("""INSERT INTO lab4.article
                               (title, body_text, language_id, conference_id)
                               VALUES (%s,%s,%s,%s) RETURNING id""",
                            (f"Статья {i}: {fake.sentence(nb_words=4)}", txt(300),
                             random.choice(lang), random.choice(confs)))
                a = cur.fetchone()[0]; arts.append(a)
                # 1..5 авторов-исследователей, чаще мало: нужны и статьи без соавторов, и большие коллективы (ЛР5)
                n_auth = random.choices([1, 2, 3, 4, 5], [30, 25, 20, 15, 10])[0]
                for r in random.sample(res, k=n_auth):
                    cur.execute("""INSERT INTO lab4.researcher_article (researcher_id, article_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (r, a))
                for x in random.sample(idxdb, k=random.randint(1, 2)):
                    cur.execute("""INSERT INTO lab4.article_indexing_db (article_id, indexing_db_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (a, x))

            # --- внешние авторы + их связь со статьями ---
            exts = []
            for i in range(1, 6*S + 1):
                cur.execute("""INSERT INTO lab4.external_author (fio, identifier, organization)
                               VALUES (%s,%s,%s) RETURNING id""",
                            (fio(random.choice(GENDER)), f"ORCID-{1000+i}", random.choice(ORGS)))
                exts.append(cur.fetchone()[0])
            for a in arts:
                for x in random.sample(exts, k=random.choices([0, 1, 2], [60, 25, 15])[0]):
                    cur.execute("""INSERT INTO lab4.external_author_article (external_author_id, article_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (x, a))

            # --- цитирования ---
            # ранние статьи цитируют чаще (вес 1/номер), как в жизни: иначе индекс Хирша у всех 0-1
            cite_w = [1 / (i + 1) for i in range(len(arts))]
            for _ in range(40*S):
                a = random.choice(arts)
                b = random.choices(arts, cite_w)[0]
                if a == b: continue
                cur.execute("""INSERT INTO lab4.citation (citing_article_id, cited_article_id)
                               VALUES (%s,%s) ON CONFLICT DO NOTHING""", (a, b))

            # --- платежи (валюта = котируемая валюта курса на дату платежа) ---
            for _ in range(15*S):
                pay_date = today - timedelta(days=random.randint(0, 365))
                cur_id = random.choice(quotes)
                rate_id = rate_by_day[(pay_date, cur_id)]
                payer, beneficiary = random.sample(res, 2)   # плательщик != получатель
                cur.execute("""INSERT INTO lab4.payment_document
                               (payment_date, amount, currency_id, payer_id, beneficiary_id, conference_id, purpose, rate_id)
                               VALUES (%s,%s,%s,%s,%s,%s,%s,%s)""",
                            (pay_date,
                             round(random.uniform(1000, 80000), 2), cur_id,
                             payer, beneficiary,
                             random.choice(confs + [None]), random.choice(PURPOSE), rate_id))

            # --- N:M связки ---
            for e in emp:
                for r in random.sample(role, k=random.randint(1, 2)):
                    cur.execute("""INSERT INTO lab4.employee_role (employee_id, role_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (e, r))
            for c in confs:
                for d in random.sample(dirs, k=random.randint(1, 2)):
                    cur.execute("""INSERT INTO lab4.direction_conference (direction_id, conference_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (d, c))
                for r in random.sample(res, k=random.randint(2, 5)):
                    cur.execute("""INSERT INTO lab4.researcher_conference (researcher_id, conference_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (r, c))
            for ev in evs:
                for r in random.sample(res, k=random.randint(1, 4)):
                    cur.execute("""INSERT INTO lab4.researcher_event (researcher_id, event_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (r, ev))
                for d in random.sample(dirs, k=random.randint(1, 2)):
                    cur.execute("""INSERT INTO lab4.direction_event (direction_id, event_id)
                                   VALUES (%s,%s) ON CONFLICT DO NOTHING""", (d, ev))

            # --- журнал активности (пары берутся из реально назначенных ролей) ---
            cur.execute("SELECT employee_id, role_id FROM lab4.employee_role")
            pairs = cur.fetchall()
            for _ in range(200*S):
                e, r = random.choice(pairs)
                # время случайное за последний год, иначе у всех записей одно и то же now()
                t = datetime.now() - timedelta(seconds=random.randint(0, 365*24*3600))
                cur.execute("""INSERT INTO lab4.activity_log (employee_id, role_id, action_time, action_type)
                               VALUES (%s,%s,%s,%s)""", (e, r, t, random.choice(ACTTYPE)))

            # обновляем статистику планировщика: иначе мелкие таблицы (< 50 строк) autovacuum
            # не анализирует, и pgAdmin в "Rows (estimated)" показывает их пустыми
            cur.execute("ANALYZE")

        conn.commit()
        print("OK: тестовые данные сгенерированы.")
    except Exception as ex:
        conn.rollback()
        print("ERROR (откатили транзакцию):", ex)
        raise
    finally:
        conn.close()

if __name__ == "__main__":
    main()