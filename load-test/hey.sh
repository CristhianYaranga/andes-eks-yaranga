#!/usr/bin/env bash
# Alternativa a k6: 4 minutos, 50 conexiones concurrentes
# Uso: ./load-test/hey.sh http://<ALB-DNS>
hey -z 4m -c 50 "$1/api/products"
