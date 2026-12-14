# Práctica del proxy inverso: script de comprobación

Los scripts `comprobar-proxy` revisan que el proxy inverso y el backend funcionan como se pide en la práctica. Su uso es obligatorio: al terminar la práctica, ejecutadlos y entregad una captura de pantalla de la salida completa, con todas las comprobaciones en `OK`.
## Cómo se ejecuta


1. Tened los tres contenedores en marcha (`proxy`, `tienda` y `conciertos`), desde la carpeta `practica_nginx_proxy`:

   ```
   docker compose up -d
   ```

2. En esa misma carpeta, lanzad el script.

   En Windows (cmd):

   ```
   ./comprobar-proxy.bat
   ```

   En Linux, macOS, WSL o Git Bash (si dice que no tiene permiso de ejecución, usad `bash comprobar-proxy.sh`):

   ```
   ./comprobar-proxy.sh
   ```


Para comprobar solo una parte, indicad su número (1, 2, 3 o 5; la 4 se comprueba a mano):

```
./comprobar-proxy.bat 2
./comprobar-proxy.sh 2
```

Si habéis publicado el proxy en otro puerto distinto del 8080:

```
comprobar-proxy.bat todas 9090
PUERTO=9090 ./comprobar-proxy.sh
```

## Qué resultado da

Cada comprobación aparece como `OK` o `FALLA`, y las que fallan indican el motivo, por ejemplo `esperado 200, recibido 404`. Al final muestra el número de comprobaciones correctas y de fallos.

