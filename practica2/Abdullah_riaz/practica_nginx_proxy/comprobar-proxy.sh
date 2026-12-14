#!/usr/bin/env bash
# Comprueba la práctica del proxy inverso. Se ejecuta desde la carpeta practica_nginx_proxy:
#   ./comprobar-proxy.sh        comprueba todas las partes
#   ./comprobar-proxy.sh 2      comprueba solo la parte 2 (partes 1, 2, 3 y 5; la 4 se comprueba a mano)
# Si usáis otro puerto: PUERTO=9090 ./comprobar-proxy.sh

PUERTO="${PUERTO:-8080}"
PARTE="${1:-todas}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
OK=0
FALLOS=0

pedir() {
  ESTADO="$(curl -s -o "$TMP/cuerpo" -D "$TMP/cab" -w '%{http_code}' \
    -H "Host: $1" "http://127.0.0.1:$PUERTO$2")" || ESTADO="000"
  CABECERAS="$(tr -d '\r' < "$TMP/cab" 2>/dev/null)"
}
cuerpo_tiene() { grep -qi -- "$1" "$TMP/cuerpo" 2>/dev/null; }
cab_tiene() { printf '%s\n' "$CABECERAS" | grep -qi -- "$1"; }
res() {
  if [ "$1" = "ok" ]; then printf '  OK     %s\n' "$2"; OK=$((OK+1))
  else printf '  FALLA  %s\n' "$2"; FALLOS=$((FALLOS+1)); fi
}
comprobar() {
  local desc="$1" codigo="$2" texto="$3"
  if [ "$ESTADO" = "000" ]; then res mal "$desc (no responde: ¿está el proxy en marcha?)"; return; fi
  if [ "$ESTADO" != "$codigo" ]; then res mal "$desc (esperado $codigo, recibido $ESTADO)"; return; fi
  if [ -n "$texto" ] && ! cuerpo_tiene "$texto"; then res mal "$desc (el contenido no es el esperado)"; return; fi
  res ok "$desc"
}
quiere() { [ "$PARTE" = "todas" ] || [ "$PARTE" = "$1" ]; }

logs() { docker compose logs --no-log-prefix --tail 60 "$1" 2>/dev/null; }
UNICO="$(date +%s)"

if quiere 1; then
  echo "Parte 1: un backend por sitio y un único punto de entrada"
  pedir tienda.localhost /;         comprobar "tienda.localhost responde 200 con la tienda" 200 "Productos de la semana"
  pedir conciertos.localhost /;     comprobar "conciertos.localhost responde 200 con el festival" 200 "Festival Ría Sonora"
  pedir tienda.localhost /carrito/; comprobar "/carrito/ responde 503 a través del proxy" 503
  pedir conciertos.localhost /tickets
  comprobar "/tickets responde 301 a través del proxy" 301
  if [ "$ESTADO" = "301" ]; then
    if cab_tiene '^Location: /entradas/$'; then res ok "/tickets redirige a /entradas/"; else res mal "/tickets no redirige a /entradas/"; fi
  fi
  PS="$(docker compose ps tienda conciertos 2>/dev/null)"
  if printf '%s\n' "$PS" | grep -q 'tienda' && printf '%s\n' "$PS" | grep -q 'conciertos' && ! printf '%s\n' "$PS" | grep -q -- '->'; then
    res ok "los backends (tienda y conciertos) no publican ningún puerto"
  else
    res mal "los backends (tienda y conciertos) no publican ningún puerto"
  fi
  sleep 1
  for SITIO in tienda conciertos; do
    if logs "$SITIO" | grep -q "^$SITIO\.localhost "; then res ok "el log de $SITIO tiene líneas que empiezan por $SITIO.localhost"; else res mal "el log de $SITIO tiene líneas que empiezan por $SITIO.localhost"; fi
  done
fi

if quiere 2; then
  echo "Parte 2: controlar lo que llega a los backends"
  DESCONOCIDO="desconocido-$UNICO.localhost"
  pedir "$DESCONOCIDO" /;           comprobar "un nombre desconocido responde 404" 404
  pedir tienda.localhost /admin/;   comprobar "/admin/ de la tienda responde 403" 403
  pedir tienda.localhost "/admin/x$UNICO"
  sleep 1
  TODOS="$(logs tienda; logs conciertos)"
  if [ -n "$TODOS" ] && ! printf '%s\n' "$TODOS" | grep -q "$DESCONOCIDO"; then res ok "el nombre desconocido no llega a ningún backend"; else res mal "el nombre desconocido no llega a ningún backend"; fi
  if [ -n "$TODOS" ] && ! printf '%s\n' "$TODOS" | grep -q "/admin/x$UNICO"; then res ok "/admin no llega al backend de la tienda"; else res mal "/admin no llega al backend de la tienda"; fi
fi

if quiere 3; then
  echo "Parte 3: la IP del cliente"
  # Con una ruta distinta cada vez, la petición llega siempre al backend aunque haya caché
  pedir tienda.localhost "/?ip=$UNICO"; pedir conciertos.localhost "/?ip=$UNICO"
  sleep 1
  for SITIO in tienda conciertos; do
    if logs "$SITIO" | grep "^$SITIO\.localhost " | grep -Eq '"[0-9a-fA-F.:]{3,}"$'; then res ok "el log de $SITIO termina con la IP del cliente"; else res mal "el log de $SITIO termina con la IP del cliente"; fi
  done
fi

if quiere 5; then
  echo "Parte 5: la caché del proxy"
  pedir tienda.localhost "/?c=$UNICO"
  if cab_tiene '^X-Cache-Status: MISS'; then res ok "la primera petición responde X-Cache-Status: MISS"; else res mal "la primera petición responde X-Cache-Status: MISS"; fi
  pedir tienda.localhost "/?c=$UNICO"
  if cab_tiene '^X-Cache-Status: HIT'; then res ok "la segunda petición responde X-Cache-Status: HIT"; else res mal "la segunda petición responde X-Cache-Status: HIT"; fi
  sleep 1
  VECES="$(logs tienda | grep -c "c=$UNICO")"
  if [ "$VECES" = "1" ]; then res ok "el backend de la tienda recibe solo una de las dos peticiones"; else res mal "el backend de la tienda recibe solo una de las dos peticiones"; fi
fi

echo
echo "Resultado: $OK correctas, $FALLOS con fallos."
[ "$FALLOS" -eq 0 ]
