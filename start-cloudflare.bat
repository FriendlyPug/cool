@echo off
setlocal enabledelayedexpansion

title The Fireflies - Cloudflare Wrangler
cd /d "%~dp0"

echo ==================================================
echo   The Fireflies - Cloudflare Wrangler Runner
echo ==================================================
echo.

where node >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Node.js is not installed or not in PATH.
  pause
  exit /b 1
)

echo [1/4] Checking frontend dependencies...
if not exist "frontend\node_modules" (
  pushd frontend
  call npm install --force
  popd
)

echo.
echo [2/4] Building The Fireflies frontend...
pushd frontend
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
echo Choose mode:
echo   [1] Deploy live to Cloudflare Pages (Wrangler Deploy)
echo   [2] Run locally on Cloudflare Wrangler (wrangler pages dev)
echo.
set "MODE=1"
set /p "MODE=Enter 1 or 2 (default 1): "

if "%MODE%"=="2" (
  echo.
  echo [3/4] Starting local Cloudflare Wrangler Pages server...
  call npx wrangler pages dev frontend\build --port 8788
  pause
  exit /b 0
)

echo.
echo [3/4] Checking Cloudflare login...
call npx wrangler whoami >nul 2>nul
if errorlevel 1 (
  call npx wrangler login
  if errorlevel 1 (
    echo [ERROR] Wrangler login failed.
    pause
    exit /b 1
  )
)

echo.
echo [4/4] Deploying to Cloudflare Pages (the-fireflies)...
call npx wrangler pages deploy frontend\build --project-name=the-fireflies
if errorlevel 1 (
  echo Creating project "the-fireflies" and retrying deploy...
  call npx wrangler pages project create the-fireflies --production-branch=main
  call npx wrangler pages deploy frontend\build --project-name=the-fireflies
)

echo.
echo ==================================================
echo   Done! Your site is live on Cloudflare Pages.
echo ==================================================
pause
