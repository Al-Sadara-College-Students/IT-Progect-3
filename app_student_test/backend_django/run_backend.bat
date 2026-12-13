@echo off
cd /d "%~dp0"
python manage.py migrate --noinput
if errorlevel 1 exit /b %errorlevel%

python manage.py runserver 0.0.0.0:8000
exit /b %errorlevel%
