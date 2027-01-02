@echo off
REM Runs the E2E tests, building the web app first when it has changed.
REM The options are those of run_e2e.sh, such as:
REM   run_e2e.bat                       everything
REM   run_e2e.bat tests\auth.spec.js    one file
REM   run_e2e.bat --skip-build --ui     with the build that is there, in a window
node "%~dp0run.js" %*
exit /b %errorlevel%
