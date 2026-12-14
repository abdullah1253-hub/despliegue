@echo off
rem Comprueba la practica del proxy inverso. Se ejecuta desde la carpeta practica_nginx_proxy:
rem   comprobar-proxy.bat          comprueba todas las partes
rem   comprobar-proxy.bat 2        comprueba solo la parte 2 (partes 1, 2, 3 y 5; la 4 se comprueba a mano)
rem   comprobar-proxy.bat todas 9090   si usais otro puerto distinto del 8080
rem Necesita curl.exe, que viene incluido en Windows 10 y Windows 11.

setlocal
set PARTE=%1
if "%PARTE%"=="" set PARTE=todas
set PUERTO=%2
if "%PUERTO%"=="" set PUERTO=8080
set OK=0
set FALLOS=0
set TMPD=%TEMP%\comprobar_proxy
if not exist "%TMPD%" mkdir "%TMPD%"
set CUERPO=%TMPD%\cuerpo.txt
set CAB=%TMPD%\cab.txt
set EST=%TMPD%\estado.txt

where curl >nul 2>nul
if errorlevel 1 (
  echo No se encuentra curl.exe, que viene incluido en Windows 10 y 11. Usad comprobar-proxy.sh desde WSL o Git Bash.
  exit /b 1
)

if not "%PARTE%"=="todas" if not "%PARTE%"=="1" goto parte2
echo Parte 1: un backend por sitio y un unico punto de entrada
call :pedir tienda.localhost /
call :comprobar "tienda.localhost responde 200 con la tienda" 200 "Productos de la semana"
call :pedir conciertos.localhost /
call :comprobar "conciertos.localhost responde 200 con el festival" 200 "Festival R"
call :pedir tienda.localhost /carrito/
call :comprobar "/carrito/ responde 503 a traves del proxy" 503
call :pedir conciertos.localhost /tickets
call :comprobar "/tickets responde 301 a traves del proxy" 301
if "%ESTADO%"=="301" call :cabecera "Location: /entradas/" "/tickets redirige a /entradas/"
docker compose ps tienda conciertos > "%TMPD%\ps.txt" 2>nul
call :sinpuertos
timeout /t 1 /nobreak >nul
call :logsitio tienda
call :logsitio conciertos
call :empieza tienda
call :empieza conciertos

:parte2
if not "%PARTE%"=="todas" if not "%PARTE%"=="2" goto parte3
echo Parte 2: controlar lo que llega a los backends
set DESC=desconocido-%RANDOM%.localhost
set ADM=/admin/x%RANDOM%
call :pedir %DESC% /
call :comprobar "un nombre desconocido responde 404" 404
call :pedir tienda.localhost /admin/
call :comprobar "/admin/ de la tienda responde 403" 403
call :pedir tienda.localhost %ADM%
timeout /t 1 /nobreak >nul
call :logsitio tienda
call :logsitio conciertos
copy /b "%TMPD%\logs_tienda.txt"+"%TMPD%\logs_conciertos.txt" "%TMPD%\todos.txt" >nul 2>nul
call :nollega "%DESC%" "el nombre desconocido no llega a ningun backend"
call :nollega "%ADM%" "/admin no llega al backend de la tienda"

:parte3
if not "%PARTE%"=="todas" if not "%PARTE%"=="3" goto parte5
echo Parte 3: la IP del cliente
rem Con una ruta distinta cada vez, la peticion llega siempre al backend aunque haya cache
set UNI3=%RANDOM%
call :pedir tienda.localhost "/?ip=%UNI3%"
call :pedir conciertos.localhost "/?ip=%UNI3%"
timeout /t 1 /nobreak >nul
call :logsitio tienda
call :logsitio conciertos
call :ipcliente tienda
call :ipcliente conciertos

:parte5
if not "%PARTE%"=="todas" if not "%PARTE%"=="5" goto fin
echo Parte 5: la cache del proxy
set UNI=%RANDOM%
call :pedir tienda.localhost "/?c=%UNI%"
call :cabecera "X-Cache-Status: MISS" "la primera peticion responde X-Cache-Status: MISS"
call :pedir tienda.localhost "/?c=%UNI%"
call :cabecera "X-Cache-Status: HIT" "la segunda peticion responde X-Cache-Status: HIT"
timeout /t 1 /nobreak >nul
call :logsitio tienda
set NUM=0
for /f %%N in ('findstr /c:"c=%UNI%" "%TMPD%\logs_tienda.txt" ^| find /c /v ""') do set NUM=%%N
if "%NUM%"=="1" (call :bien "el backend de la tienda recibe solo una de las dos peticiones") else call :mal "el backend de la tienda recibe solo una de las dos peticiones (lineas en su log: %NUM%)"

:fin
echo.
echo Resultado: %OK% correctas, %FALLOS% con fallos.
if %FALLOS% gtr 0 exit /b 1
exit /b 0

rem ---------- funciones ----------

:sinpuertos
set SP=1
findstr /c:"tienda" "%TMPD%\ps.txt" >nul || set SP=0
findstr /c:"conciertos" "%TMPD%\ps.txt" >nul || set SP=0
findstr /c:"->" "%TMPD%\ps.txt" >nul && set SP=0
if "%SP%"=="1" (call :bien "los backends (tienda y conciertos) no publican ningun puerto") else call :mal "los backends (tienda y conciertos) no deberian publicar ningun puerto"
goto :eof

:logsitio
rem logsitio nombre-del-servicio: guarda sus ultimas lineas de log
docker compose logs --no-log-prefix --tail 60 %~1 > "%TMPD%\logs_%~1.txt" 2>nul
goto :eof

:empieza
findstr /b /c:"%~1.localhost " "%TMPD%\logs_%~1.txt" >nul
if errorlevel 1 (call :mal "el log de %~1 no tiene lineas que empiecen por %~1.localhost") else call :bien "el log de %~1 tiene lineas que empiezan por %~1.localhost"
goto :eof

:nollega
rem nollega "texto" "descripcion": el texto no debe aparecer en los logs de los backends
set TAM=0
for %%F in ("%TMPD%\todos.txt") do set TAM=%%~zF
if "%TAM%"=="0" call :mal "%~2 - no se pueden leer los logs de los backends" & goto :eof
findstr /c:"%~1" "%TMPD%\todos.txt" >nul
if errorlevel 1 (call :bien "%~2") else call :mal "%~2"
goto :eof

:ipcliente
rem Busca una IP (cuatro numeros separados por puntos) justo despues de "numero, espacio y comillas".
rem Asi solo coincide con la ultima columna, y no depende de como termine la linea ni de que valga "-".
findstr /b /c:"%~1.localhost " "%TMPD%\logs_%~1.txt" | findstr /r /c:"[0-9] .[0-9]*\.[0-9]*\.[0-9]*\.[0-9]*" >nul
if errorlevel 1 (call :mal "el log de %~1 no termina con la IP del cliente") else call :bien "el log de %~1 termina con la IP del cliente"
goto :eof

:pedir
rem pedir nombre-del-sitio /ruta
del "%CUERPO%" "%CAB%" "%EST%" >nul 2>nul
curl -s -o "%CUERPO%" -D "%CAB%" -w "%%{http_code}" -H "Host: %~1" "http://127.0.0.1:%PUERTO%%~2" > "%EST%" 2>nul
set ESTADO=000
set /p ESTADO=<"%EST%"
goto :eof

:comprobar
rem comprobar "descripcion" codigo ["texto del cuerpo"]
if "%ESTADO%"=="000" call :mal "%~1 - no responde: esta el proxy en marcha?" & goto :eof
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
