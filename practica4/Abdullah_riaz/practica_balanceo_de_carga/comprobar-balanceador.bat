@echo off
setlocal EnableExtensions
rem ----------------------------------------------------------------
rem  Comprobacion de la practica guiada de balanceo de carga
rem  Ejecutar desde la carpeta de la practica (la de compose.yaml):
rem    comprobar-balanceador.bat              comprobacion final
rem    comprobar-balanceador.bat 2.1          estado esperado al acabar el apartado 2.1
rem    comprobar-balanceador.bat 2.1 9090     si habeis publicado otro puerto
rem  Apartados: 1.5  2.1  2.2  3.1  3.2  3.3  final
rem ----------------------------------------------------------------

set APT=%~1
if not defined APT set APT=final
if "%APT%"=="3.4" set APT=final
set PUERTO=%~2
if not defined PUERTO set PUERTO=8080
if not defined CURL set CURL=curl.exe

set VALIDO=0
for %%A in (1.5 2.1 2.2 3.1 3.2 3.3 final) do if "%APT%"=="%%A" set VALIDO=1
if "%VALIDO%"=="0" (
  echo   [ERROR] Apartado no valido: %APT%
  echo   Uso: comprobar-balanceador.bat [1.5 ^| 2.1 ^| 2.2 ^| 3.1 ^| 3.2 ^| 3.3 ^| final] [puerto]
  goto :fin
)

rem ---- estado que se espera en cada apartado ----
set NREQ=15
set REPARTO=todas
set REINTENTOS=1
set EXP_WEIGHT=0
set EXP_IPHASH=0
set EXP_FALLOS=0
set EXP_BACKUP=0
set PARADA1=0
if "%APT%"=="2.1" (
  set EXP_WEIGHT=1
  set REPARTO=pesos
)
if "%APT%"=="2.2" (
  set EXP_IPHASH=1
  set REPARTO=una
)
if "%APT%"=="3.1" (
  set EXP_FALLOS=1
  set REINTENTOS=3
)
if "%APT%"=="3.2" (
  set EXP_FALLOS=1
  set PARADA1=1
  set REPARTO=sin1
)
if "%APT%"=="3.3" (
  set EXP_FALLOS=1
  set REINTENTOS=3
)
if "%APT%"=="final" (
  set EXP_FALLOS=1
  set EXP_BACKUP=1
  set REPARTO=respaldo
  set REINTENTOS=3
)

set TOTAL=0
set PASADAS=0
set RESP=%TEMP%\comprobar_balanceo_resp.txt
set NGX=%TEMP%\comprobar_balanceo_nginx.txt
set SERV=%TEMP%\comprobar_balanceo_servicios.txt

echo ================================================================
echo   COMPROBACION - Practica guiada de balanceo de carga
echo ================================================================
echo   Usuario  : %USERNAME%
echo   Equipo   : %COMPUTERNAME%
echo   Fecha    : %DATE%  %TIME:~0,8%
echo   Carpeta  : %CD%
echo   Apartado : %APT%
echo ----------------------------------------------------------------

docker compose version >nul 2>&1
if errorlevel 1 (
  echo   [ERROR] No se encuentra docker compose. Arranca Docker Desktop y vuelve a ejecutar el script.
  goto :fin
)
where %CURL% >nul 2>&1
if errorlevel 1 (
  echo   [ERROR] No se encuentra curl.exe. Hace falta Windows 10 o superior.
  goto :fin
)
if not exist compose.yaml if not exist compose.yml if not exist docker-compose.yml (
  echo   [ERROR] No hay compose.yaml en esta carpeta. Ejecuta el script desde la carpeta de la practica.
  goto :fin
)

echo.
echo 1. Contenedores
docker compose ps --services --status running > "%SERV%" 2>nul
for %%S in (proxy tienda1 tienda2 tienda3 conciertos) do call :servicio %%S

echo.
echo 2. Respuestas a traves del proxy
call :codigo tienda.localhost /
if "%CODIGO%"=="200" ( call :resultado OK "La tienda responde 200 en el puerto %PUERTO%" ) else ( call :resultado FALLO "La tienda no responde 200 en el puerto %PUERTO%, codigo %CODIGO%" )
call :codigo conciertos.localhost /
if "%CODIGO%"=="200" ( call :resultado OK "Los conciertos responden 200" ) else ( call :resultado FALLO "Los conciertos no responden 200, codigo %CODIGO%" )
call :codigo tienda.localhost /admin/
if "%CODIGO%"=="403" ( call :resultado OK "/admin/ responde 403" ) else ( call :resultado FALLO "/admin/ no responde 403, codigo %CODIGO%" )

echo.
echo 3. Reparto entre las replicas, %NREQ% peticiones a /servidor
set INTENTO=0
:reparto
set /a INTENTO+=1
if exist "%RESP%" del "%RESP%"
for /L %%i in (1,1,%NREQ%) do %CURL% -s -m 10 -H "Host: tienda.localhost" http://localhost:%PUERTO%/servidor >> "%RESP%" 2>nul
call :contar
if "%BIEN%"=="1" goto :reparto_fin
if %INTENTO% LSS %REINTENTOS% (
  echo   Puede que nginx este recuperando alguna replica, nuevo intento en 15 segundos [%INTENTO% de %REINTENTOS%]
  ping -n 16 127.0.0.1 >nul
  goto :reparto
)
:reparto_fin
echo   Peticiones atendidas por cada replica: tienda1 = %N1%, tienda2 = %N2%, tienda3 = %N3%
if "%TOT%"=="%NREQ%" ( call :resultado OK "Las %NREQ% peticiones han recibido respuesta" ) else ( call :resultado FALLO "Solo %TOT% de las %NREQ% peticiones han recibido respuesta" )
call :rep_%REPARTO%

echo.
echo 4. Configuracion del proxy
docker compose exec -T proxy nginx -T > "%NGX%" 2>&1
set "PAT=syntax is ok"
call :buscar "La configuracion de nginx es valida"
set "PAT=^[^#]*upstream *tienda_backends"
call :buscar "Existe el grupo upstream tienda_backends"
set "PAT=^[^#]*zone *tienda_backends"
call :buscar "El grupo tiene una zona de memoria compartida"
if "%EXP_WEIGHT%"=="1" (
  set "PAT=^[^#]*server *tienda1.*weight=3"
  call :buscar "tienda1 tiene weight=3"
) else (
  set "PAT=^[^#]*server.*weight="
  call :ausente "No queda ningun weight de las pruebas anteriores"
)
if "%EXP_IPHASH%"=="1" (
  set "PAT=^[^#]*ip_hash"
  call :buscar "Esta activado ip_hash"
) else (
  set "PAT=^[^#]*ip_hash"
  call :ausente "No queda ip_hash de las pruebas anteriores"
)
if "%EXP_FALLOS%"=="1" call :config_fallos
if "%EXP_BACKUP%"=="1" (
  set "PAT=^[^#]*server *tienda3.*backup"
  call :buscar "tienda3 esta marcada como backup"
)
if "%EXP_FALLOS%"=="1" if "%EXP_BACKUP%"=="0" (
  set "PAT=^[^#]*server *tienda3.*backup"
  call :ausente "tienda3 todavia no esta marcada como backup"
)

echo.
echo ----------------------------------------------------------------
echo   Comprobaciones superadas: %PASADAS% de %TOTAL%
if "%PASADAS%"=="%TOTAL%" (
  if "%APT%"=="final" (
    echo   RESULTADO: PRACTICA COMPLETA
  ) else (
    echo   RESULTADO: APARTADO %APT% CORRECTO
  )
) else (
  echo   RESULTADO: hay comprobaciones sin superar, revisa las lineas [FALLO]
)
echo ----------------------------------------------------------------
if "%APT%"=="final" echo   Haz una captura de esta ventana completa para entregarla.
goto :fin

rem ---------------- subrutinas ----------------

:resultado
rem uso: call :resultado OK|FALLO "mensaje"
set /a TOTAL+=1
if "%~1"=="OK" (
  set /a PASADAS+=1
  echo   [ OK ]   %~2
) else (
  echo   [FALLO]  %~2
)
exit /b

:servicio
rem uso: call :servicio nombre   OK si esta en marcha (tienda1 debe estar parada en el apartado 3.2)
findstr /B /C:"%~1" "%SERV%" >nul 2>&1
if errorlevel 1 (set EN=0) else (set EN=1)
if "%~1"=="tienda1" if "%PARADA1%"=="1" goto :servicio_parada
if "%EN%"=="1" ( call :resultado OK "El servicio %~1 esta en marcha" ) else ( call :resultado FALLO "El servicio %~1 no esta en marcha" )
exit /b
:servicio_parada
if "%EN%"=="0" ( call :resultado OK "El servicio tienda1 esta parado" ) else ( call :resultado FALLO "El servicio tienda1 deberia estar parado" )
exit /b

:codigo
rem uso: call :codigo sitio ruta   deja el codigo HTTP en CODIGO
set CODIGO=000
for /f %%c in ('%CURL% -s -m 10 -o NUL -w "%%{http_code}" -H "Host: %~1" http://localhost:%PUERTO%%~2') do set CODIGO=%%c
exit /b

:contar
rem cuenta las respuestas de cada replica en RESP y decide si el reparto es el esperado (BIEN)
set N1=0
set N2=0
set N3=0
if exist "%RESP%" (
  for /f %%x in ('findstr /B /C:"tienda1" "%RESP%" 2^>nul') do set /a N1+=1
  for /f %%x in ('findstr /B /C:"tienda2" "%RESP%" 2^>nul') do set /a N2+=1
  for /f %%x in ('findstr /B /C:"tienda3" "%RESP%" 2^>nul') do set /a N3+=1
)
set /a TOT=N1+N2+N3
set VIVAS=0
if %N1% GTR 0 set /a VIVAS+=1
if %N2% GTR 0 set /a VIVAS+=1
if %N3% GTR 0 set /a VIVAS+=1
set MAS=0
if %N1% GTR %N2% if %N1% GTR %N3% set MAS=1
set BIEN=0
if not "%TOT%"=="%NREQ%" exit /b
if "%REPARTO%"=="todas" if "%VIVAS%"=="3" set BIEN=1
if "%REPARTO%"=="pesos" if "%VIVAS%"=="3" if "%MAS%"=="1" set BIEN=1
if "%REPARTO%"=="una" if "%VIVAS%"=="1" set BIEN=1
if "%REPARTO%"=="sin1" if "%N1%"=="0" if %N2% GTR 0 if %N3% GTR 0 set BIEN=1
if "%REPARTO%"=="respaldo" if "%N3%"=="0" if %N1% GTR 0 if %N2% GTR 0 set BIEN=1
exit /b

:rep_todas
if %N1% GTR 0 ( call :resultado OK "Responde tienda1" ) else ( call :resultado FALLO "No responde tienda1" )
if %N2% GTR 0 ( call :resultado OK "Responde tienda2" ) else ( call :resultado FALLO "No responde tienda2" )
if %N3% GTR 0 ( call :resultado OK "Responde tienda3" ) else ( call :resultado FALLO "No responde tienda3" )
exit /b

:rep_pesos
if "%VIVAS%"=="3" ( call :resultado OK "Responden las tres replicas" ) else ( call :resultado FALLO "No responden las tres replicas" )
if "%MAS%"=="1" ( call :resultado OK "tienda1 recibe mas peticiones que cada una de las otras" ) else ( call :resultado FALLO "tienda1 no recibe mas peticiones que las otras" )
exit /b

:rep_una
if "%VIVAS%"=="1" ( call :resultado OK "Todas las peticiones las atiende una sola replica" ) else ( call :resultado FALLO "Las peticiones se reparten entre %VIVAS% replicas y deberian ir a una sola" )
exit /b

:rep_sin1
if "%N1%"=="0" ( call :resultado OK "tienda1 parada no recibe peticiones" ) else ( call :resultado FALLO "tienda1 recibe peticiones y deberia estar parada" )
if %N2% GTR 0 ( call :resultado OK "Responde tienda2" ) else ( call :resultado FALLO "No responde tienda2" )
if %N3% GTR 0 ( call :resultado OK "Responde tienda3" ) else ( call :resultado FALLO "No responde tienda3" )
exit /b

:rep_respaldo
if %N1% GTR 0 ( call :resultado OK "Responde tienda1" ) else ( call :resultado FALLO "No responde tienda1" )
if %N2% GTR 0 ( call :resultado OK "Responde tienda2" ) else ( call :resultado FALLO "No responde tienda2" )
if "%N3%"=="0" ( call :resultado OK "tienda3 no recibe peticiones, es la replica de respaldo" ) else ( call :resultado FALLO "tienda3 recibe peticiones y deberia ser solo de respaldo" )
exit /b

:config_fallos
for %%S in (tienda1 tienda2 tienda3) do (
  set "PAT=^[^#]*server *%%S.*max_fails=2"
  call :buscar "%%S tiene max_fails=2"
  set "PAT=^[^#]*server *%%S.*fail_timeout=30s"
  call :buscar "%%S tiene fail_timeout=30s"
)
set "PAT=^[^#]*proxy_connect_timeout *3s"
call :buscar "Esta configurado proxy_connect_timeout 3s"
set "PAT=^[^#]*proxy_next_upstream.*http_502.*http_503.*http_504"
call :buscar "Esta configurado proxy_next_upstream con 502, 503 y 504"
exit /b

:buscar
rem uso: set "PAT=expresion" y call :buscar "descripcion"   OK si PAT aparece en la configuracion
findstr /R /C:"%PAT%" "%NGX%" >nul 2>&1
if errorlevel 1 ( call :resultado FALLO %1 ) else ( call :resultado OK %1 )
exit /b

:ausente
rem uso: set "PAT=expresion" y call :ausente "descripcion"   OK si PAT NO aparece
findstr /R /C:"%PAT%" "%NGX%" >nul 2>&1
if errorlevel 1 ( call :resultado OK %1 ) else ( call :resultado FALLO %1 )
exit /b

:fin
endlocal
