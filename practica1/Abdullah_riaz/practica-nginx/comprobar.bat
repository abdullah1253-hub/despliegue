@echo off
rem Comprueba la practica de nginx. Se ejecuta desde la carpeta practica-nginx:
rem   comprobar.bat          comprueba todas las partes
rem   comprobar.bat 2        comprueba solo la parte 2
rem   comprobar.bat todas 9090   si usais otro puerto distinto del 8080
rem Necesita curl.exe, que viene incluido en Windows 10 y Windows 11.

setlocal
set PARTE=%1
if "%PARTE%"=="" set PARTE=todas
set PUERTO=%2
if "%PUERTO%"=="" set PUERTO=8080
set OK=0
set FALLOS=0
set TMPD=%TEMP%\comprobar_nginx
if not exist "%TMPD%" mkdir "%TMPD%"
set CUERPO=%TMPD%\cuerpo.txt
set CAB=%TMPD%\cab.txt
set EST=%TMPD%\estado.txt

where curl >nul 2>nul
if errorlevel 1 (
  echo No se encuentra curl.exe. Usad comprobar.py si tenis Python.
  exit /b 1
)

if not "%PARTE%"=="todas" if not "%PARTE%"=="1" goto parte2
echo Parte 1: el sitio de la tienda
call :pedir tienda.localhost /
call :comprobar "tienda.localhost/ responde 200 con la portada" 200 "Productos de la semana"
call :pedir tienda.localhost /css/estilo.css
call :comprobar "tienda.localhost/css/estilo.css responde 200" 200
call :pedir tienda.localhost /no-existe
call :comprobar "tienda.localhost/no-existe responde 404" 404

:parte2
if not "%PARTE%"=="todas" if not "%PARTE%"=="2" goto parte3
echo Parte 2: un segundo sitio y el servidor por defecto
call :pedir conciertos.localhost /
call :comprobar "conciertos.localhost/ responde 200 con su portada" 200 "Festival R"
call :pedir tienda.localhost /
call :comprobar "tienda.localhost/ sigue mostrando la tienda" 200 "Tienda Atl"
call :pedir otro.localhost /
call :comprobar "un nombre desconocido responde 404" 404
call :pedir 127.0.0.1:%PUERTO% /
call :comprobar "la IP 127.0.0.1 tambien responde 404" 404

:parte3
if not "%PARTE%"=="todas" if not "%PARTE%"=="3" goto parte4
echo Parte 3: formato de logs
call :pedir tienda.localhost /
call :pedir conciertos.localhost /
timeout /t 1 /nobreak >nul
docker compose logs --no-log-prefix --tail 40 nginx > "%TMPD%\logs.txt" 2>nul
findstr /b /c:"tienda.localhost " "%TMPD%\logs.txt" >nul
if errorlevel 1 (call :mal "el log no tiene lineas que empiecen por tienda.localhost") else call :bien "el log tiene lineas que empiezan por tienda.localhost"
findstr /b /c:"conciertos.localhost " "%TMPD%\logs.txt" >nul
if errorlevel 1 (call :mal "el log no tiene lineas que empiecen por conciertos.localhost") else call :bien "el log tiene lineas que empiezan por conciertos.localhost"

:parte4
if not "%PARTE%"=="todas" if not "%PARTE%"=="4" goto fin
echo Parte 4: tienda
call :pedir tienda.localhost /no-existe
call :comprobar "una pagina que no existe muestra 404.html con estado 404" 404 "gina no encontrada"
call :pedir tienda.localhost /404.html
call :comprobar "/404.html no se puede pedir directamente (estado 404)" 404
call :pedir tienda.localhost /carrito/
call :comprobar "/carrito/ responde 503 con 50x.html" 503 "Servicio no disponible"
call :pedir tienda.localhost /carrito/ropa
call :comprobar "/carrito/ropa responde 503" 503
echo Parte 4: conciertos
call :pedir conciertos.localhost /tickets
call :comprobar "/tickets responde 301" 301
if "%ESTADO%"=="301" call :cabecera "Location: /entradas/" "/tickets redirige a /entradas/ (sin perder el puerto)"
call :pedir conciertos.localhost /descargas/
call :comprobar "/descargas/ muestra el listado de archivos" 200 "programa.pdf"
call :pedir conciertos.localhost /img/logo.svg
call :comprobar "/img/logo.svg responde 200" 200
call :cabecera "Cache-Control: max-age=604800" "/img/logo.svg lleva Cache-Control: max-age=604800"
call :pedir conciertos.localhost /
findstr /b /i /c:"Cache-Control:" "%CAB%" >nul
if errorlevel 1 (call :bien "la portada no lleva Cache-Control") else call :mal "la portada no deberia llevar Cache-Control"

:fin
echo.
echo Resultado: %OK% correctas, %FALLOS% con fallos.
if %FALLOS% gtr 0 exit /b 1
exit /b 0

rem ---------- funciones ----------

:pedir
rem pedir nombre-del-sitio /ruta
del "%CUERPO%" "%CAB%" "%EST%" >nul 2>nul
curl -s -o "%CUERPO%" -D "%CAB%" -w "%%{http_code}" -H "Host: %~1" "http://127.0.0.1:%PUERTO%%~2" > "%EST%" 2>nul
set ESTADO=000
set /p ESTADO=<"%EST%"
goto :eof

:comprobar
rem comprobar "descripcion" codigo ["texto del cuerpo"]
if "%ESTADO%"=="000" call :mal "%~1 - no responde: esta el contenedor en marcha?" & goto :eof
if not "%ESTADO%"=="%~2" call :mal "%~1 - esperado %~2, recibido %ESTADO%" & goto :eof
if not "%~3"=="" findstr /i /c:"%~3" "%CUERPO%" >nul || (call :mal "%~1 - el contenido no es el esperado" & goto :eof)
call :bien "%~1"
goto :eof

:cabecera
rem cabecera "Texto que debe empezar la cabecera" "descripcion"
findstr /b /i /c:"%~1" "%CAB%" >nul
if errorlevel 1 (call :mal "%~2") else call :bien "%~2"
goto :eof

:bien
echo   OK     %~1
set /a OK+=1
goto :eof

:mal
echo   FALLA  %~1
set /a FALLOS+=1
goto :eof
