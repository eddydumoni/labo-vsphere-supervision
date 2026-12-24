#!/usr/bin/env bash
# Contrôle la chaîne de supervision. Ne modifie rien.
# Usage : ./controle.sh [dossier de la supervision]
set -u
cd "${1:-/opt/supervision}" || exit 2
erreurs=0
ok()  { printf '[OK]     %s\n' "$1"; }
ko()  { printf '[ERREUR] %s\n' "$1"; erreurs=$((erreurs + 1)); }
test_url() { if curl -fsS -m 5 -o /dev/null "$2"; then ok "$1 répond"; else ko "$1 ne répond pas : $2"; fi; }

services=$(docker compose config --services)
if [ -z "$services" ]; then ko "Impossible de lire la liste des conteneurs"; fi
for service in $services; do
  if [ -n "$(docker compose ps -q --status running "$service")" ]; then
    ok "Conteneur $service"
  else
    ko "Conteneur $service arrêté : docker compose logs --tail 50 $service"
  fi
done

test_url Prometheus http://localhost:9090/-/ready
test_url Grafana    http://localhost:3000/api/health
test_url Graylog    http://localhost:9000/api/system/lbstatus

etats=$(curl -fsS -m 5 http://localhost:9090/api/v1/targets | grep -o '"health":"[a-z]*"')
total=$(printf '%s' "$etats" | grep -c health)
actives=$(printf '%s' "$etats" | grep -c '"up"')
if [ "$total" -gt 0 ] && [ "$actives" = "$total" ]; then ok "$actives sources de mesures actives sur $total"; else ko "$actives source(s) de mesures active(s) sur $total"; fi
messages=$(docker compose exec -T opensearch curl -fsS -m 5 -H 'Content-Type: application/json' \
  'http://localhost:9200/graylog_*/_count' -d '{"query":{"range":{"timestamp":{"gte":"now-10m"}}}}' \
  | sed -n 's/.*"count":\([0-9]*\).*/\1/p')
if [ "${messages:-0}" -gt 0 ]; then ok "$messages logs reçus en 10 minutes"; else ko "Aucun log reçu en 10 minutes"; fi

disque=$(df --output=pcent / | tail -1 | tr -dc '0-9')
if [ "$disque" -lt 80 ]; then ok "Disque utilisé à $disque %"; else ko "Disque utilisé à $disque %"; fi

echo
if [ "$erreurs" = 0 ]; then echo "Tout fonctionne."; else echo "$erreurs problème(s) à corriger."; exit 1; fi
