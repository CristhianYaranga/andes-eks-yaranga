#!/usr/bin/env bash
# Fase 8: bucle de curl durante el rolling update. Cuenta errores (código != 200).
# Uso: ./scripts/curl-loop.sh http://<ALB>/api/products
set -u
URL="$1"; OK=0; ERR=0
trap 'echo; echo "RESUMEN -> OK: $OK  ERRORES: $ERR"; exit 0' INT
while true; do
  OUT="$(curl -s -o /tmp/body -w '%{http_code}' --max-time 3 "$URL")"
  if [ "$OUT" = "200" ]; then
    OK=$((OK+1)); V="$(grep -o '"version":"[^"]*"' /tmp/body)"
    echo "$(date +%T) 200 $V"
  else
    ERR=$((ERR+1)); echo "$(date +%T) ERROR $OUT"
  fi
  sleep 0.2
done
