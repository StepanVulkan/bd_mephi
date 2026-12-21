DROP SCHEMA IF EXISTS lab4 CASCADE;
CREATE SCHEMA lab4;
SET search_path TO lab4, public;

CREATE TABLE role (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name VARCHAR(100) NOT NULL UNIQUE, description VARCHAR(500));
COMMENT ON TABLE role IS 'Роль';

CREATE TABLE title (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name VARCHAR(100) NOT NULL UNIQUE, description VARCHAR(500));
COMMENT ON TABLE title IS 'Звание';

CREATE TABLE language (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name VARCHAR(100) NOT NULL UNIQUE, description VARCHAR(500));
COMMENT ON TABLE language IS 'Язык';

CREATE TABLE event_type (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name VARCHAR(100) NOT NULL UNIQUE);
COMMENT ON TABLE event_type IS 'Тип мероприятия';

CREATE TABLE work_type (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name VARCHAR(200) NOT NULL UNIQUE, requirements VARCHAR(2000));
COMMENT ON TABLE work_type IS 'Тип работы';

CREATE TABLE indexing_db (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name VARCHAR(200) NOT NULL UNIQUE, level VARCHAR(20) NOT NULL CHECK (level IN ('локальная','всероссийская','международная')));
COMMENT ON TABLE indexing_db IS 'БД индексирования';

CREATE TABLE currency (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, code CHAR(3) NOT NULL UNIQUE CHECK (code ~ '^[A-Z]{3}$'), name VARCHAR(100) NOT NULL);
COMMENT ON TABLE currency IS 'Валюта';

CREATE TABLE location (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, name VARCHAR(300) NOT NULL UNIQUE, address VARCHAR(500) NOT NULL);
COMMENT ON TABLE location IS 'Место проведения';

CREATE TABLE currency_rate (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    base_currency_id BIGINT NOT NULL REFERENCES currency(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    quote_currency_id BIGINT NOT NULL REFERENCES currency(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    rate_date DATE NOT NULL,
    rate NUMERIC(18,6) NOT NULL CHECK (rate > 0),
    CHECK (base_currency_id <> quote_currency_id),
    UNIQUE (base_currency_id, quote_currency_id, rate_date),
    UNIQUE (id, quote_currency_id)
);
COMMENT ON TABLE currency_rate IS 'Курс валют (на дату)';

CREATE TABLE employee (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    uniq_number VARCHAR(50) NOT NULL UNIQUE,
    fio VARCHAR(200) NOT NULL,
    gender VARCHAR(10) NOT NULL CHECK (gender IN ('мужской','женский')),
    email VARCHAR(100) NOT NULL UNIQUE CHECK (email ~* '^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$'),
    position VARCHAR(100),
    login VARCHAR(50) NOT NULL UNIQUE CHECK (login ~ '^[a-zA-Z0-9_.\-]{3,50}$'),
    password VARCHAR(255) NOT NULL,
    account_status VARCHAR(20) NOT NULL DEFAULT 'активный' CHECK (account_status IN ('активный','заблокирован','удалён'))
);
COMMENT ON TABLE employee IS 'Сотрудник';

CREATE TABLE researcher (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id BIGINT NOT NULL UNIQUE REFERENCES employee(id) ON DELETE CASCADE ON UPDATE CASCADE,
    title_id BIGINT REFERENCES title(id) ON DELETE SET NULL ON UPDATE CASCADE,
    status VARCHAR(50) NOT NULL CHECK (status IN ('сотрудник','аспирант','магистрант','бакалавр','специалист','лицеист')),
    rating NUMERIC(10,2) NOT NULL DEFAULT 0.00 CHECK (rating >= 0),
    supervisor_id BIGINT REFERENCES researcher(id) ON DELETE SET NULL ON UPDATE CASCADE,
    recruiter_id BIGINT REFERENCES researcher(id) ON DELETE SET NULL ON UPDATE CASCADE,
    CHECK (supervisor_id IS NULL OR supervisor_id <> id),
    CHECK (recruiter_id IS NULL OR recruiter_id <> id)
);
COMMENT ON TABLE researcher IS 'Исследователь';

CREATE TABLE direction (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(200) NOT NULL UNIQUE,
    work_description VARCHAR(2000),
    parent_id BIGINT REFERENCES direction(id) ON DELETE SET NULL ON UPDATE CASCADE,
    head_researcher_id BIGINT NOT NULL REFERENCES researcher(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CHECK (parent_id IS NULL OR parent_id <> id)
);
COMMENT ON TABLE direction IS 'Направление исследований';

CREATE TABLE conference (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(300) NOT NULL,
    conference_date DATE NOT NULL,
    location_id BIGINT NOT NULL REFERENCES location(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    status VARCHAR(50) NOT NULL CHECK (status IN ('местная','всероссийская','международная')),
    is_paid BOOLEAN NOT NULL DEFAULT FALSE,
    previous_conference_id BIGINT UNIQUE REFERENCES conference(id) ON DELETE SET NULL ON UPDATE CASCADE,
    CHECK (previous_conference_id IS NULL OR previous_conference_id <> id)
);
COMMENT ON TABLE conference IS 'Конференция';

CREATE TABLE event (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(300) NOT NULL,
    event_type_id BIGINT NOT NULL REFERENCES event_type(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    location_id BIGINT NOT NULL REFERENCES location(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    organizer VARCHAR(300) NOT NULL,
    description VARCHAR(2000),
    event_date DATE NOT NULL,
    effect VARCHAR(20) NOT NULL CHECK (effect IN ('позитивный','негативный'))
);
COMMENT ON TABLE event IS 'Мероприятие';

CREATE TABLE work (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(300) NOT NULL,
    work_type_id BIGINT NOT NULL REFERENCES work_type(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    direction_id BIGINT NOT NULL REFERENCES direction(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    executor_id BIGINT NOT NULL REFERENCES researcher(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    start_date DATE NOT NULL,
    end_date DATE CHECK (end_date IS NULL OR end_date >= start_date),
    language_id BIGINT REFERENCES language(id) ON DELETE SET NULL ON UPDATE CASCADE,
    result VARCHAR(2000) NOT NULL
);
COMMENT ON TABLE work IS 'Работа';

CREATE TABLE article (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title VARCHAR(500) NOT NULL,
    body_text TEXT,
    language_id BIGINT NOT NULL REFERENCES language(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    conference_id BIGINT NOT NULL REFERENCES conference(id) ON DELETE RESTRICT ON UPDATE CASCADE
);
COMMENT ON TABLE article IS 'Статья';

CREATE TABLE external_author (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    fio VARCHAR(200) NOT NULL,
    identifier VARCHAR(100) NOT NULL UNIQUE,
    organization VARCHAR(300)
);
COMMENT ON TABLE external_author IS 'Сторонний автор';

CREATE TABLE payment_document (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    payment_date DATE NOT NULL DEFAULT CURRENT_DATE,
    amount NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    currency_id BIGINT NOT NULL REFERENCES currency(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    payer_id BIGINT NOT NULL REFERENCES researcher(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    beneficiary_id BIGINT NOT NULL REFERENCES researcher(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    conference_id BIGINT REFERENCES conference(id) ON DELETE SET NULL ON UPDATE CASCADE,
    purpose VARCHAR(20) NOT NULL CHECK (purpose IN ('участие','поездка')),
    rate_id BIGINT NOT NULL REFERENCES currency_rate(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CHECK (payer_id <> beneficiary_id),
    FOREIGN KEY (rate_id, currency_id) REFERENCES currency_rate(id, quote_currency_id) ON DELETE RESTRICT ON UPDATE CASCADE
);
COMMENT ON TABLE payment_document IS 'Платёжный документ';

CREATE TABLE employee_role (employee_id BIGINT NOT NULL REFERENCES employee(id) ON DELETE CASCADE ON UPDATE CASCADE, role_id BIGINT NOT NULL REFERENCES role(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (employee_id, role_id));
COMMENT ON TABLE employee_role IS 'Сотрудник_Роль';

CREATE TABLE direction_conference (direction_id BIGINT NOT NULL REFERENCES direction(id) ON DELETE CASCADE ON UPDATE CASCADE, conference_id BIGINT NOT NULL REFERENCES conference(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (direction_id, conference_id));
COMMENT ON TABLE direction_conference IS 'Направление_Конференция';

CREATE TABLE researcher_conference (researcher_id BIGINT NOT NULL REFERENCES researcher(id) ON DELETE CASCADE ON UPDATE CASCADE, conference_id BIGINT NOT NULL REFERENCES conference(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (researcher_id, conference_id));
COMMENT ON TABLE researcher_conference IS 'Исследователь_Конференция';

CREATE TABLE researcher_article (researcher_id BIGINT NOT NULL REFERENCES researcher(id) ON DELETE CASCADE ON UPDATE CASCADE, article_id BIGINT NOT NULL REFERENCES article(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (researcher_id, article_id));
COMMENT ON TABLE researcher_article IS 'Исследователь_Статья';

CREATE TABLE external_author_article (external_author_id BIGINT NOT NULL REFERENCES external_author(id) ON DELETE CASCADE ON UPDATE CASCADE, article_id BIGINT NOT NULL REFERENCES article(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (external_author_id, article_id));
COMMENT ON TABLE external_author_article IS 'Сторонний_автор_Статья';

CREATE TABLE researcher_event (researcher_id BIGINT NOT NULL REFERENCES researcher(id) ON DELETE CASCADE ON UPDATE CASCADE, event_id BIGINT NOT NULL REFERENCES event(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (researcher_id, event_id));
COMMENT ON TABLE researcher_event IS 'Исследователь_Мероприятие';

CREATE TABLE direction_event (direction_id BIGINT NOT NULL REFERENCES direction(id) ON DELETE CASCADE ON UPDATE CASCADE, event_id BIGINT NOT NULL REFERENCES event(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (direction_id, event_id));
COMMENT ON TABLE direction_event IS 'Направление_Мероприятие';

CREATE TABLE article_indexing_db (article_id BIGINT NOT NULL REFERENCES article(id) ON DELETE CASCADE ON UPDATE CASCADE, indexing_db_id BIGINT NOT NULL REFERENCES indexing_db(id) ON DELETE CASCADE ON UPDATE CASCADE, PRIMARY KEY (article_id, indexing_db_id));
COMMENT ON TABLE article_indexing_db IS 'Статья_БД_индексирования';

CREATE TABLE citation (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    citing_article_id BIGINT NOT NULL REFERENCES article(id) ON DELETE CASCADE ON UPDATE CASCADE,
    cited_article_id BIGINT NOT NULL REFERENCES article(id) ON DELETE CASCADE ON UPDATE CASCADE,
    UNIQUE (citing_article_id, cited_article_id),
    CHECK (citing_article_id <> cited_article_id)
);
COMMENT ON TABLE citation IS 'Цитирование';

CREATE TABLE activity_log (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id BIGINT NOT NULL REFERENCES employee(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    role_id BIGINT NOT NULL REFERENCES role(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    action_time TIMESTAMPTZ NOT NULL DEFAULT now(),
    action_type VARCHAR(100) NOT NULL
);
COMMENT ON TABLE activity_log IS 'Журнал активности';