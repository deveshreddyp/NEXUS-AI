@echo off
setlocal EnableDelayedExpansion

echo [NEXUS AI] Starting up...

:: 1. Check Python 3.10+
python --version >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Python is not installed. Please install Python 3.10+
    exit /b 1
)

python -c "import sys; sys.exit(1 if sys.version_info < (3,10) else 0)" >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Python 3.10+ is required.
    exit /b 1
)

:: 2. Check Node.js 18+
node -v >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Node.js is not installed. Please install Node.js 18+
    exit /b 1
)

for /f "tokens=1* delims=v." %%a in ('node -v') do set NODE_MAJOR=%%b
if %NODE_MAJOR% lss 18 (
    echo [ERROR] Node.js 18+ is required. Found v%NODE_MAJOR%
    exit /b 1
)

:: 3. Check backend\.env
if not exist "backend\.env" (
    if exist "backend\.env.example" (
        copy "backend\.env.example" "backend\.env" >nul
        echo [WARNING] No .env found -- created from template. Add your GEMINI_API_KEY to backend\.env for real AI mode
    )
)

:: 4. Create and activate virtual environment
cd backend
if not exist "venv" (
    python -m venv venv
    if %errorlevel% neq 0 (
        echo [ERROR] Failed to create virtual environment
        exit /b 1
    )
)

call venv\Scripts\activate.bat

:: 5. Install backend dependencies silently
pip install -r requirements.txt -q
if %errorlevel% neq 0 (
    echo [ERROR] Failed to install backend dependencies
    exit /b 1
)

:: 7. Start FastAPI backend in background
start /B "NexusAI_Backend" uvicorn main:app --reload --port 8000 >nul 2>&1

cd ..

:: 8. Wait & Check health
timeout /t 2 /nobreak >nul

powershell -Command "try { $r = Invoke-RestMethod -Uri 'http://localhost:8000/health' -ErrorAction Stop; if ($r.status -eq 'online') { exit 0 } else { exit 1 } } catch { exit 1 }"
if %errorlevel% neq 0 (
    echo [ERROR] Backend failed to start
    for /f "tokens=5" %%a in ('netstat -aon ^| findstr :8000 ^| findstr LISTENING') do taskkill /F /PID %%a >nul 2>&1
    exit /b 1
)

:: 6. Install frontend dependencies
cd frontend
if not exist "node_modules" (
    call npm install --silent
    if %errorlevel% neq 0 (
        echo [ERROR] Failed to install frontend dependencies
        exit /b 1
    )
)

:: 9. Start frontend
start /B "NexusAI_Frontend" npm run dev >nul 2>&1

cd ..

:: 10. Print summary
echo.
echo    ✅ NexusAI is running
echo.
echo    Backend API  -^>  http://localhost:8000
echo    Frontend UI  -^>  http://localhost:5173
echo    API Docs     -^>  http://localhost:8000/docs
echo.
echo    Press any key to stop all services
echo.

pause >nul

:: Stop services
echo Stopping services...
for /f "tokens=5" %%a in ('netstat -aon ^| findstr :8000 ^| findstr LISTENING') do taskkill /F /PID %%a >nul 2>&1
for /f "tokens=5" %%a in ('netstat -aon ^| findstr :5173 ^| findstr LISTENING') do taskkill /F /PID %%a >nul 2>&1
echo Done.

endlocal
