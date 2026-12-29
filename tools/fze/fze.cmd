@echo off
setlocal DisableDelayedExpansion
for /f "tokens=2 delims=:" %%P in ('chcp') do set "OLD_CP=%%P"
chcp 65001 >nul
set "PATH=%~dp0;%PATH%"
set "FZF_DEFAULT_COMMAND=python.exe -I ranked.py"
python.exe -I "%~dp0ranked.py" --select --disabled --no-sort --prompt="Everything> " --with-shell "cmd.exe /d /v:off /c" --bind "start:reload(python.exe -I ranked.py)+first,change:reload(python.exe -I ranked.py)+first"
set "RESULT=%errorlevel%"
chcp %OLD_CP% >nul
exit /b %RESULT%
