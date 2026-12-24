# Sécurité

## Mesures en place

| Mesure | Détail |
| --- | --- |
| Moindre privilège | Le compte vCenter de la supervision a le rôle Lecture seule |
| Secrets hors du dépôt | Mots de passe dans `.env` et `secrets/`, exclus par `.gitignore` |
| Identité de vCenter vérifiée | Telegraf contrôle le certificat avec l'autorité de vCenter |
| Services internes isolés | OpenSearch, MongoDB, Telegraf et node-exporter ne sont pas publiés sur le réseau |
| Pare-feu des ESXi | Seule la règle de sortie `syslog` a été activée |
| Versions fixées | Aucune image Docker en `latest` |

## Limites connues

Ce projet est un laboratoire isolé. Ces points doivent être corrigés avant un usage en production.

| Limite | Correction prévue |
| --- | --- |
| Prometheus sans mot de passe | Proxy inverse avec authentification |
| OpenSearch et MongoDB sans mot de passe sur le réseau interne de Docker | Activer leur authentification |
| Interfaces en HTTP | HTTPS avec un certificat de l'entreprise |
| Logs en syslog TCP non chiffré | Syslog TLS |
| Alertes visibles seulement dans Prometheus | Alertmanager avec envoi par e-mail |
| Un seul serveur de supervision | Second serveur ou surveillance externe |
| SSH actif sur les ESXi | Le désactiver hors maintenance |
| Une seule carte par commutateur virtuel | Deux cartes physiques |
| Pas de stockage partagé | iSCSI, NFS ou vSAN pour que HA puisse redémarrer les VM |

## Avant de publier une modification

- Ne jamais ajouter `.env`, `secrets/`, un certificat ou une clé.
- Masquer les clés de licence, les e-mails et les noms dans les captures.
