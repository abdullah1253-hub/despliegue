@echo off
rem Comprueba la practica de HTTPS. Se ejecuta desde la carpeta de la practica:
rem   comprobar-https.bat
rem   comprobar-https.bat 9090 9443     si habeis publicado otros puertos (HTTP y HTTPS)
rem Necesita curl.exe, que viene incluido en Windows 10 y Windows 11.

setlocal
set PHTTP=%1
if "%PHTTP%"=="" set PHTTP=8080
set PHTTPS=%2
if "%PHTTPS%"=="" set PHTTPS=8443
set OK=0
set FALLOS=0
set TMPD=%TEMP%\comprobar_https
if not exist "%TMPD%" mkdir "%TMPD%"
set CUERPO=%TMPD%\cuerpo.txt
set CAB=%TMPD%\cab.txt
set EST=%TMPD%\estado.txt
set UNI=%RANDOM%

where curl >nul 2>nul
if errorlevel 1 (
  echo No se encuentra curl.exe, que viene incluido en Windows 10 y 11. Usad comprobar-https.sh desde WSL o Git Bash.
  exit /b 1
)

echo Certificado y clave
call :existe certs\proxy.crt "certs/proxy.crt" "apartado 1.1"
call :existe certs\proxy.key "certs/proxy.key" "apartado 1.1"

echo HTTPS en el proxy
call :pedirhttps -k /
if "%ESTADO%"=="000" (
  call :mal "https://tienda.localhost:%PHTTPS% responde 200 con la tienda - no responde: esta el proxy en marcha con el puerto %PHTTPS% publicado?"
) else if "%ESTADO%"=="200" (
  findstr /i /c:"Productos de la semana" "%CUERPO%" >nul
  if errorlevel 1 (call :mal "https://tienda.localhost:%PHTTPS% responde 200 pero el contenido no es el de la tienda") else call :bien "https://tienda.localhost:%PHTTPS% responde 200 con la tienda"
) else (
  call :mal "https://tienda.localhost:%PHTTPS% responde 200 con la tienda - recibido %ESTADO%"
)
if exist certs\proxy.crt (call :certvalido) else call :mal "el proxy presenta certs/proxy.crt y es valido para tienda.localhost - falta el certificado"

echo Redireccion de HTTP a HTTPS
call :pedirhttp "/ofertas?x=%UNI%"
if "%ESTADO%"=="000" (
  call :mal "http://tienda.localhost:%PHTTP% responde 301 - no responde: esta el proxy en marcha?"
) else if "%ESTADO%"=="301" (
  call :bien "http://tienda.localhost:%PHTTP% responde 301"
  findstr /b /i /c:"Location: https://tienda.localhost:%PHTTPS%/ofertas?x=%UNI%" "%CAB%" >nul
  if errorlevel 1 (call :mal "la redireccion no lleva a https://tienda.localhost:%PHTTPS% conservando la ruta y los parametros") else call :bien "la redireccion lleva a la misma ruta por HTTPS"
) else (
  call :mal "http://tienda.localhost:%PHTTP% responde 301 - recibido %ESTADO%"
)

echo.
echo Resultado: %OK% correctas, %FALLOS% con fallos.
if %FALLOS% gtr 0 exit /b 1
exit /b 0

rem ---------- funciones ----------

:existe
rem existe ruta-windows "ruta mostrada" "apartado"
set TAM=0
if exist %1 for %%F in (%1) do set TAM=%%~zF
if "%TAM%"=="0" (call :mal "no existe %~2 (%~3)") else call :bien "existe %~2"
goto :eof

:certvalido
call :pedirhttps cacert /
if "%ESTADO%"=="200" (call :bien "el proxy presenta certs/proxy.crt y es valido para tienda.localhost") else call :mal "el proxy no presenta certs/proxy.crt o no es valido para tienda.localhost"
goto :eof

:pedirhttps
rem pedirhttps -k /ruta   o   pedirhttps cacert /ruta
del "%CUERPO%" "%CAB%" "%EST%" >nul 2>nul
if "%1"=="-k" (
  curl -s -k --ssl-no-revoke -o "%CUERPO%" -D "%CAB%" -w "%%{http_code}" --resolve tienda.localhost:%PHTTPS%:127.0.0.1 "https://tienda.localhost:%PHTTPS%%~2" > "%EST%" 2>nul
) else (
  curl -s --ssl-no-revoke --cacert certs\proxy.crt -o "%CUERPO%" -D "%CAB%" -w "%%{http_code}" --resolve tienda.localhost:%PHTTPS%:127.0.0.1 "https://tienda.localhost:%PHTTPS%%~2" > "%EST%" 2>nul
)
set ESTADO=000
set /p ESTADO=<"%EST%"
goto :eof

:pedirhttp
rem pedirhttp /ruta
del "%CUERPO%" "%CAB%" "%EST%" >nul 2>nul
curl -s -o "%CUERPO%" -D "%CAB%" -w "%%{http_code}" -H "Host: tienda.localhost" "http://127.0.0.1:%PHTTP%%~1" > "%EST%" 2>nul
set ESTADO=000
set /p ESTADO=<"%EST%"
goto :eof

:bien
echo   OK     %~1
set /a OK+=1
goto :eof

:mal
echo   FALLA  %~1
set /a FALLOS+=1
goto :eof
