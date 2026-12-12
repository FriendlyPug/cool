@echo off
setlocal enabledelayedexpansion

title The Fireflies - Start API ^& Deploy via Wrangler
cd /d "%~dp0"

echo ==================================================
echo   The Fireflies - API + Wrangler Pages Deploy
echo ==================================================
echo.

where node >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Node.js is not installed or not in PATH.
  pause
  exit /b 1
)

echo NOTE: The backend uses Express + MongoDB + Socket.IO, which cannot run
echo inside a stateless Cloudflare Worker directly. Instead, this script can:
echo   - Start the Node API locally and expose it via a Cloudflare Tunnel, OR
echo   - Point the Cloudflare Pages frontend at an existing API URL.
echo.
set "API_BASE="
set /p "API_BASE=Enter your live API URL (or press ENTER to run API locally with Cloudflare Tunnel): "

if "%API_BASE%"=="" (
  echo.
  echo [1/5] Starting local MongoDB ^& Backend API on port 3000...
  start "The Fireflies - MongoDB" /min cmd /c "cd /d "%~dp0backend" && node -e "const {MongoMemoryServer}=require('mongodb-memory-server');(async()=>{const m=await MongoMemoryServer.create({instance:{ip:'127.0.0.1',port:27017,dbName:'accord'}});console.log('MongoDB ready:',m.getUri());setInterval(()=>{},60000);})();""
  timeout /t 4 /nobreak >nul
  start "The Fireflies - API Server" /min cmd /c "cd /d "%~dp0backend" && npm run start:prod"
  timeout /t 4 /nobreak >nul

  where cloudflared >nul 2>nul
  if errorlevel 1 (
    echo [WARN] cloudflared not found. Install it with: winget install Cloudflare.cloudflared
    echo Falling back to http://localhost:3000 for the API URL.
    set "API_BASE=http://localhost:3000"
  ) else (
    echo Starting Cloudflare Tunnel for http://localhost:3000...
    if exist "%TEMP%\fireflies-tunnel.log" del "%TEMP%\fireflies-tunnel.log"
    start "The Fireflies - Cloudflare Tunnel" /min cmd /c "cloudflared tunnel --url http://localhost:3000 --logfile "%TEMP%\fireflies-tunnel.log""
    echo Waiting for public tunnel URL...
    for /l %%i in (1,1,15) do (
      timeout /t 1 /nobreak >nul
      for /f "usebackq delims=" %%u in (`powershell -NoProfile -Command "if (Test-Path '%TEMP%\fireflies-tunnel.log') { $m = Select-String -Path '%TEMP%\fireflies-tunnel.log' -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' | Select-Object -First 1; if ($m) { $m.Matches[0].Value } }"`) do (
        set "API_BASE=%%u"
      )
      if not "!API_BASE!"=="" goto :got_url
    )
    :got_url
    if "!API_BASE!"=="" (
      echo [WARN] Could not detect tunnel URL yet. Falling back to http://localhost:3000.
      set "API_BASE=http://localhost:3000"
    ) else (
      echo Public API Tunnel Ready: !API_BASE!
    )
  )
)

echo.
echo Using API URL: !API_BASE!

echo.
echo [2/5] Checking Cloudflare Wrangler authentication...
call npx wrangler whoami >nul 2>nul
if errorlevel 1 (
  echo Not logged into Cloudflare yet. Opening Wrangler login...
  call npx wrangler login
  if errorlevel 1 (
    echo [ERROR] Wrangler login failed.
    pause
    exit /b 1
  )
)

echo.
echo [3/5] Ensuring frontend dependencies are installed...
if not exist "frontend\node_modules" (
  pushd frontend
  call npm install --force
  popd
)

echo.
echo [4/5] Building The Fireflies frontend pointing to !API_BASE!...
pushd frontend
set "REACT_APP_ROOT_API_URL=!API_BASE!"
set "REACT_APP_API_URL=!API_BASE!/v2"
set "REACT_APP_CDN_URL=!API_BASE!/assets"
call npx dotenv -e env/.env.prod craco build
if errorlevel 1 (
  popd
  echo [ERROR] Frontend build failed.
  pause
  exit /b 1
)
popd

echo /* /index.html 200> "frontend\build\_redirects"

echo.
echo [5/5] Uploading frontend to Cloudflare Pages via Wrangler...
call npx wrangler pages deploy frontend\build --project-name=the-fireflies
if errorlevel 1 (
  echo.
  echo Creating Cloudflare Pages project "the-fireflies" and retrying...
  call npx wrangler pages project create the-fireflies --production-branch=main
  call npx wrangler pages deploy frontend\build --project-name=the-fireflies
)

echo.
echo ==================================================
echo   Deploy finished!
echo   API: !API_BASE!
echo   Keep the minimized API/Tunnel windows open if running locally.
echo ==================================================
pause
