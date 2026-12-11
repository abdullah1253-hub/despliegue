#!/usr/bin/env bash
# Comprueba la práctica de nginx. Se ejecuta desde la carpeta practica-nginx:
#   ./comprobar.sh        comprueba todas las partes
#   ./comprobar.sh 2      comprueba solo la parte 2
# Si usáis otro puerto: PUERTO=9090 ./comprobar.sh

PUERTO="${PUERTO:-8080}"
PARTE="${1:-todas}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
OK=0
FALLOS=0

# pide una ruta de un sitio: pedir nombre-del-sitio /ruta
pedir() {
  ESTADO="$(curl -s -o "$TMP/cuerpo" -D "$TMP/cab" -w '%{http_code}' \
    -H "Host: $1" "http://127.0.0.1:$PUERTO$2")" || ESTADO="000"
  CABECERAS="$(tr -d '\r' < "$TMP/cab" 2>/dev/null)"
}
cuerpo_tiene() { grep -qi -- "$1" "$TMP/cuerpo" 2>/dev/null; }
cab_tiene() { printf '%s\n' "$CABECERAS" | grep -qi -- "$1"; }

# resultado de cada comprobación
res() {
  if [ "$1" = "ok" ]; then
    printf '  OK     %s\n' "$2"; OK=$((OK+1))
  else
    printf '  FALLA  %s\n' "$2"; FALLOS=$((FALLOS+1))
  fi
}
# comprobar "descripción" código [texto-del-cuerpo]
comprobar() {
  local desc="$1" codigo="$2" texto="$3"
  if [ "$ESTADO" = "000" ]; then res mal "$desc (no responde: ¿está el contenedor en marcha?)"; return; fi
  if [ "$ESTADO" != "$codigo" ]; then res mal "$desc (esperado $codigo, recibido $ESTADO)"; return; fi
  if [ -n "$texto" ] && ! cuerpo_tiene "$texto"; then res mal "$desc (el contenido no es el esperado)"; return; fi
  res ok "$desc"
}
quiere() { [ "$PARTE" = "todas" ] || [ "$PARTE" = "$1" ]; }

if quiere 1; then
  echo "Parte 1: el sitio de la tienda"
  pedir tienda.localhost /;           comprobar "tienda.localhost/ responde 200 con la portada" 200 "Productos de la semana"
  pedir tienda.localhost /css/estilo.css; comprobar "tienda.localhost/css/estilo.css responde 200" 200
  pedir tienda.localhost /no-existe;  comprobar "tienda.localhost/no-existe responde 404" 404
fi

if quiere 2; then
  echo "Parte 2: un segundo sitio y el servidor por defecto"
  pedir conciertos.localhost /;       comprobar "conciertos.localhost/ responde 200 con su portada" 200 "Festival Ría Sonora"
  pedir tienda.localhost /;           comprobar "tienda.localhost/ sigue mostrando la tienda" 200 "Tienda Atlántica"
  pedir otro.localhost /;             comprobar "un nombre desconocido responde 404" 404
  ESTADO="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PUERTO/" || echo 000)"
  comprobar "la IP 127.0.0.1 también responde 404" 404
fi

if quiere 3; then
  echo "Parte 3: formato de logs"
  pedir tienda.localhost /; pedir conciertos.localhost /
  sleep 1
  LOGS="$(docker compose logs --no-log-prefix --tail 40 nginx 2>/dev/null)"
  if printf '%s\n' "$LOGS" | grep -q '^tienda\.localhost '; then res ok "el log tiene líneas que empiezan por tienda.localhost"; else res mal "el log no tiene líneas que empiecen por tienda.localhost"; fi
  if printf '%s\n' "$LOGS" | grep -q '^conciertos\.localhost '; then res ok "el log tiene líneas que empiezan por conciertos.localhost"; else res mal "el log no tiene líneas que empiecen por conciertos.localhost"; fi
fi

if quiere 4; then
  echo "Parte 4: tienda"
  pedir tienda.localhost /no-existe;  comprobar "una página que no existe muestra 404.html con estado 404" 404 "Página no encontrada"
  pedir tienda.localhost /404.html;   comprobar "/404.html no se puede pedir directamente (estado 404)" 404
  pedir tienda.localhost /carrito/;   comprobar "/carrito/ responde 503 con 50x.html" 503 "Servicio no disponible"
  pedir tienda.localhost /carrito/ropa; comprobar "/carrito/ropa responde 503" 503
  echo "Parte 4: conciertos"
  pedir conciertos.localhost /tickets
  comprobar "/tickets responde 301" 301
  if [ "$ESTADO" = "301" ]; then
    if cab_tiene '^Location: /entradas/$'; then res ok "/tickets redirige a /entradas/ (sin perder el puerto)"; else res mal "/tickets no redirige a /entradas/ con Location: /entradas/"; fi
  fi
  pedir conciertos.localhost /descargas/; comprobar "/descargas/ muestra el listado de archivos" 200 "programa.pdf"
  pedir conciertos.localhost /img/logo.svg
  comprobar "/img/logo.svg responde 200" 200
  if cab_tiene '^Cache-Control: max-age=604800'; then res ok "/img/logo.svg lleva Cache-Control: max-age=604800"; else res mal "/img/logo.svg no lleva Cache-Control: max-age=604800"; fi
  pedir conciertos.localhost /
  if cab_tiene '^Cache-Control:'; then res mal "la portada no debería llevar Cache-Control"; else res ok "la portada no lleva Cache-Control"; fi
fi

echo
echo "Resultado: $OK correctas, $FALLOS con fallos."
[ "$FALLOS" -eq 0 ]
