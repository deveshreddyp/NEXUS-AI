#!/bin/bash

# Function to print error and exit
die() {
    echo -e "\033[0;31m[ERROR]\033[0m $1"
    exit 1
}

echo -e "\033[0;36m[NEXUS AI] Starting up...\033[0m"

# 1. Check Python 3.10+
PY_CMD=""
if command -v python3 &> /dev/null; then
    PY_CMD="python3"
elif command -v python &> /dev/null; then
    PY_CMD="python"
else
    die "Python is not installed. Please install Python 3.10+"
fi

if ! $PY_CMD -c "import sys; sys.exit(1 if sys.version_info < (3,10) else 0)" &> /dev/null; then
    die "Python 3.10+ is required."
fi

# 2. Check Node.js 18+
if ! command -v node &> /dev/null; then
    die "Node.js is not installed. Please install Node.js 18+"
fi

NODE_MAJOR=$(node -v | cut -d'v' -f2 | cut -d'.' -f1)
if [ "$NODE_MAJOR" -lt 18 ]; then
    die "Node.js 18+ is required."
fi

# 3. Check backend/.env
if [ ! -f "backend/.env" ]; then
    if [ -f "backend/.env.example" ]; then
        cp backend/.env.example backend/.env
        echo -e "\033[0;33m[WARNING]\033[0m No .env found — created from template. Add your GEMINI_API_KEY to backend/.env for real AI mode"
    fi
fi

# 4. Create and activate virtual environment
cd backend || die "backend directory not found"
if [ ! -d "venv" ]; then
    $PY_CMD -m venv venv || die "Failed to create virtual environment"
fi

if [ -f "venv/bin/activate" ]; then
    source venv/bin/activate
elif [ -f "venv/Scripts/activate" ]; then
    source venv/Scripts/activate
else
    die "Could not find activation script for virtual environment"
fi

# 5. Install backend dependencies silently
pip install -r requirements.txt -q || die "Failed to install backend dependencies"

# 7. Start FastAPI backend
uvicorn main:app --reload --port 8000 > /dev/null 2>&1 &
BACKEND_PID=$!

cd ..

# 8. Wait & Check health
sleep 2
HEALTH=$(curl -s http://localhost:8000/health || echo 'failed')
if ! echo "$HEALTH" | grep -q '"status".*"online"'; then
    kill $BACKEND_PID 2>/dev/null
    die "Backend failed to start"
fi

# 6. Install frontend dependencies
cd frontend || die "frontend directory not found"
if [ ! -d "node_modules" ]; then
    npm install --silent || die "Failed to install frontend dependencies"
fi

# 9. Start frontend
npm run dev > /dev/null 2>&1 &
FRONTEND_PID=$!

cd ..

# 10. Print summary
echo ""
echo -e "   \033[0;32m✅ NexusAI is running\033[0m"
echo ""
echo -e "   Backend API  \033[0;37m→\033[0m  \033[0;36mhttp://localhost:8000\033[0m"
echo -e "   Frontend UI  \033[0;37m→\033[0m  \033[0;36mhttp://localhost:5173\033[0m"
echo -e "   API Docs     \033[0;37m→\033[0m  \033[0;36mhttp://localhost:8000/docs\033[0m"
echo ""
echo "   Press Ctrl+C to stop all services"
echo ""

# 11. Trap Ctrl+C
cleanup() {
    echo ""
    echo -e "\033[0;33mStopping services...\033[0m"
    kill $BACKEND_PID 2>/dev/null
    kill $FRONTEND_PID 2>/dev/null
    exit 0
}

trap cleanup SIGINT SIGTERM

wait $BACKEND_PID $FRONTEND_PID
