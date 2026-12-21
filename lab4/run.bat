@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"

set PSQL_PATH="C:\Program Files\PostgreSQL\18\bin\psql.exe"
set "SCALE=%~1"
if "%SCALE%"=="" set "SCALE=1"

set "PGHOST=localhost"
set "PGPORT=5432"
set "PGUSER=postgres"
set "PGPASSWORD=12345"
set "PGDATABASE=lab4_db"
set "PGCLIENTENCODING=UTF8"
set "PYTHONIOENCODING=utf-8"
set PSQL=%PSQL_PATH% -w -v ON_ERROR_STOP=1

if not exist %PSQL_PATH% ( echo ERROR: psql not found: %PSQL_PATH% & goto :fail )

%PSQL% -d postgres -q -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='%PGDATABASE%' AND pid<>pg_backend_pid();" >nul || goto :fail

%PSQL% -d postgres -q -c "DROP DATABASE IF EXISTS %PGDATABASE%;" || goto :fail
%PSQL% -d postgres -q -c "CREATE DATABASE %PGDATABASE% WITH ENCODING 'UTF8' TEMPLATE template0;" || goto :fail

%PSQL% -d %PGDATABASE% -q -c "SET client_min_messages = warning;" -f 01_schema.sql || goto :fail

%PSQL% -d %PGDATABASE% -q -f 02_seed.sql || goto :fail

python generate_data.py %SCALE% || goto :fail

echo Done.
pause
exit /b 0

:fail
echo.
echo FAILED - see the error above.
pause
exit /b 1
