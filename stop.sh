#!/bin/bash

echo "Stopping NexusAI services..."

if command -v lsof &> /dev/null; then
    BACKEND_PIDS=$(lsof -ti:8000)
    if [ ! -z "$BACKEND_PIDS" ]; then
        kill -9 $BACKEND_PIDS 2>/dev/null
        echo "Killed backend process(es) on port 8000"
    fi
    
    FRONTEND_PIDS=$(lsof -ti:5173)
    if [ ! -z "$FRONTEND_PIDS" ]; then
        kill -9 $FRONTEND_PIDS 2>/dev/null
        echo "Killed frontend process(es) on port 5173"
    fi
else
    fuser -k 8000/tcp 2>/dev/null && echo "Killed backend on port 8000"
    fuser -k 5173/tcp 2>/dev/null && echo "Killed frontend on port 5173"
fi

echo "Done."
