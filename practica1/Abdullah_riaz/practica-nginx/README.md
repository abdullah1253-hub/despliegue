# Práctica de nginx: script de comprobación

El script `comprobar.bat` revisa que la configuración de nginx que habéis creado funciona como se pide en la práctica. Sirve como comprobación extra: las pruebas en el navegador (F12 → Red) siguen siendo la forma principal de verificar cada apartado.

## Cómo se ejecuta



1. Tened el contenedor en marcha, desde la carpeta `practica-nginx`:

   ```
   docker compose up -d
   ```

2. En esa misma carpeta, lanzad el script.

   En Windows (cmd):

   ```
   ./comprobar.bat
   ```

   En Linux, macOS, WSL o Git Bash (si dice que no tiene permiso de ejecución:

   ```
   ./comprobar.sh
   ```


Para comprobar solo una parte (por ejemplo, después de terminarla), indicad su número:

```
./comprobar.bat 2
./comprobar.sh 2

```

Si habéis publicado nginx en otro puerto distinto del 8080:

```
./comprobar.bat todas 9090
PUERTO=9090 ./comprobar.sh
```

## Qué resultado da

Cada comprobación aparece como `OK` o `FALLA`, y las que fallan indican el motivo, por ejemplo `esperado 404, recibido 200`. Al final muestra el número de comprobaciones correctas y de fallos. Si el contenedor no está en marcha, os lo dirá.

Las partes dependen unas de otras: si todavía no habéis hecho la parte 2, es normal que `./comprobar.sh` marque sus comprobaciones como `FALLA`. 
## Qué comprueba

**Parte 1: el sitio de la tienda**

- `tienda.localhost` responde 200 y muestra la portada de la tienda.
- `tienda.localhost/css/estilo.css` responde 200.
- Una página que no existe en la tienda responde 404.

**Parte 2: un segundo sitio y el servidor por defecto**

- `conciertos.localhost` responde 200 y muestra la portada del festival.
- La tienda sigue mostrando su propio contenido.
- Un nombre desconocido (`otro.localhost`) responde 404.
- Pedir el servidor por su IP (`127.0.0.1`) también responde 404.

**Parte 3: formato de logs**

- El log del contenedor tiene líneas que empiezan por `tienda.localhost`.
- El log del contenedor tiene líneas que empiezan por `conciertos.localhost`.

Esta parte lee el log con `docker compose logs`, así que hay que lanzar el script desde la carpeta donde está el `compose.yaml`.

**Parte 4: errores, redirecciones y otras reglas**

Tienda:

- Una página que no existe muestra la página `404.html` de la tienda, con estado 404.
- `/404.html` no se puede pedir directamente (responde 404).
- `/carrito/` y `/carrito/ropa` responden 503 y muestran `50x.html`.

Conciertos:

- `/tickets` responde 301 y redirige a `/entradas/` sin perder el puerto.
- `/descargas/` muestra el listado de archivos de la carpeta.
- `/img/logo.svg` responde 200 y lleva `Cache-Control: max-age=604800`.
- La portada no lleva `Cache-Control`.

## Qué no comprueba

- No mira el contenido de vuestros archivos de `conf`: solo cómo responde nginx. Si una comprobación falla, revisad el apartado correspondiente de la práctica y ejecutad `docker compose exec nginx nginx -t` para ver si hay errores de sintaxis.
- No comprueba el `compose.yaml` en sí: para eso, `docker compose config`.
