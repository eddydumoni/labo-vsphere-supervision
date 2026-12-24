#!/usr/bin/env bash
# Sauvegarde les fichiers de configuration et les réglages de Graylog (MongoDB).
# Les mesures et les logs ne sont pas inclus.
# L'archive contient les mots de passe : la garder dans un endroit protégé.
# Usage : ./sauvegarde.sh <dossier de destination> [dossier de la supervision]
set -euo pipefail
umask 077
destination=${1:?Usage : ./sauvegarde.sh <dossier de destination> [dossier de la supervision]}
mkdir -p "$destination"
destination=$(cd "$destination" && pwd)
cd "${2:-/opt/supervision}"
date=$(date +%Y%m%d-%H%M%S)

docker compose exec -T mongodb mongodump --quiet --archive --gzip --db graylog > "$destination/graylog-$date.gz"
tar -czf "$destination/configuration-$date.tar.gz" .

gzip -t "$destination/graylog-$date.gz"
tar -tzf "$destination/configuration-$date.tar.gz" > /dev/null
echo "Sauvegarde vérifiée dans $destination"
ls -lh "$destination/graylog-$date.gz" "$destination/configuration-$date.tar.gz"
