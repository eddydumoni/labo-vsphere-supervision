# Infrastructure VMware vSphere 7 supervisée

[![Vérification](https://github.com/eddydumoni/labo-vsphere-supervision/actions/workflows/verification.yml/badge.svg)](https://github.com/eddydumoni/labo-vsphere-supervision/actions/workflows/verification.yml)
![vSphere](https://img.shields.io/badge/vSphere-7.0_U3-607078)
![Debian](https://img.shields.io/badge/Debian-13-A81D33?logo=debian&logoColor=white)
![Prometheus](https://img.shields.io/badge/Prometheus-3.17-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-13.4-F46800?logo=grafana&logoColor=white)
![Graylog](https://img.shields.io/badge/Graylog-7.2-FF3633?logo=graylog&logoColor=white)

Laboratoire monté dans VMware Workstation Pro : un cluster de deux ESXi administré par vCenter, avec DRS, vMotion et vSphere HA. Un serveur Debian surveille l'ensemble, déclenche des alertes et centralise les logs.

![Schéma de l'infrastructure](docs/images/architecture.png)

## Résultats

| Fonction | Résultat | Preuve |
| --- | --- | --- |
| Migration à chaud avec vMotion, dans les deux sens | Réussi | [Partie 1, section 8](docs/01-infrastructure-vsphere.md#8-vmotion--migration-à-chaud) |
| Placement automatique avec DRS | Réussi | [Partie 1, section 7](docs/01-infrastructure-vsphere.md#7-drs--répartition-automatique-de-la-charge) |
| Mesures des ESXi et des VM dans Grafana | Réussi | [Partie 2, section 6](docs/02-supervision-et-logs.md#6-tableaux-de-bord-grafana) |
| Logs des ESXi et de vCenter dans Graylog | Réussi | [Partie 2, section 7](docs/02-supervision-et-logs.md#7-centralisation-des-logs-avec-graylog) |
| Alerte sur une panne simulée, après 2 minutes | Réussi | [Partie 2, section 8](docs/02-supervision-et-logs.md#8-alertes-et-tests) |
| Retour automatique après un redémarrage, en moins de 2 minutes | Réussi | [Partie 2, section 8](docs/02-supervision-et-logs.md#8-alertes-et-tests) |
| Bascule HA après la panne d'un hôte | Non testé : il faut un stockage partagé | [Partie 1, section 9](docs/01-infrastructure-vsphere.md#9-vsphere-ha--haute-disponibilité) |

## Aperçu

| Grafana | Graylog |
| --- | --- |
| ![Tableau de bord Grafana](docs/images/grafana.jpg) | ![Logs des ESXi dans Graylog](docs/images/graylog.jpg) |

## Documentation

| Document | Contenu |
| --- | --- |
| [1. Infrastructure vSphere](docs/01-infrastructure-vsphere.md) | ESXi, réseau, vCenter, DRS, vMotion, HA, incident résolu : 74 captures |
| [2. Supervision et logs](docs/02-supervision-et-logs.md) | Installation, tableaux de bord, Graylog, alertes et tests : 31 captures |
| [3. Exploitation](docs/03-exploitation.md) | Contrôle, alertes, sauvegarde, mise à jour |
| [4. Sécurité](docs/04-securite.md) | Mesures en place et limites avant la production |
| [Schémas](schemas) | 19 pages, au format draw.io modifiable et en PDF |
| [Versions PDF et Word](docs/telechargements) | Les parties 1 et 2 à télécharger |

## Composants

| Outil | Version | Rôle |
| --- | --- | --- |
| Telegraf | 1.41.0 | Lit vCenter et teste la présence des machines |
| node-exporter | 1.13.1 | Mesure le serveur Debian |
| Prometheus | 3.17.0 | Stocke les mesures et calcule les alertes |
| Grafana | 13.4.1 | Trois tableaux de bord chargés automatiquement |
| Graylog | 7.2.3 | Reçoit et recherche les logs |
| OpenSearch, MongoDB | 2.19.9, 7.0.50 | Stockage de Graylog |

## Incident résolu

Une migration vMotion restait bloquée à 22 %, alors que le contrôle de compatibilité était réussi.

- **Cause :** les cartes vMotion des deux ESXi étaient reliées à deux réseaux virtuels différents.
- **Correction :** remplacement de `vmnic2` par `vmnic1` sur le commutateur vMotion d'ESXi2.
- **Résultat :** la migration suivante a réussi.

L'analyse complète est dans la [partie 1, section 10](docs/01-infrastructure-vsphere.md#10-incident-rencontré-et-solution).

## Installer la supervision

**Prérequis :** un serveur Debian 13, Docker et Docker Compose, un vCenter 7 et un compte vCenter en lecture seule.

1. Copier le projet :

   ```bash
   git clone https://github.com/eddydumoni/labo-vsphere-supervision.git
   mkdir -p /opt/supervision/secrets
   cp -r labo-vsphere-supervision/supervision/. labo-vsphere-supervision/scripts /opt/supervision/
   chmod +x /opt/supervision/scripts/*.sh
   cd /opt/supervision
   ```

2. Adapter les adresses IP et les noms dans `docker-compose.yml`, `prometheus/` et `telegraf/`.

3. Préparer le système pour OpenSearch :

   ```bash
   echo 'vm.max_map_count=262144' > /etc/sysctl.d/90-opensearch.conf
   sysctl --system
   ```

4. Créer les secrets :
   - copier `.env.example` vers `.env` ;
   - `GRAYLOG_PASSWORD_SECRET` : une valeur aléatoire, par exemple avec `openssl rand -hex 48` ;
   - `GRAYLOG_ROOT_PASSWORD_SHA2` : l'empreinte SHA-256 du mot de passe `admin` de Graylog ;
   - `secrets/grafana_mdp` : le mot de passe `admin` de Grafana ;
   - `secrets/vcenter_mdp` : le mot de passe du compte de supervision.

   Les deux derniers fichiers doivent être lisibles par les conteneurs Grafana et Telegraf.

5. Placer le certificat de l'autorité de vCenter dans `vcenter-ca.pem`.

6. Démarrer, puis contrôler :

   ```bash
   docker compose config -q
   docker compose up -d
   scripts/controle.sh
   ```

   Le contrôle des logs reste en erreur jusqu'à l'étape 7.

7. Créer l'entrée Syslog TCP 1514 dans Graylog, puis configurer les ESXi et vCenter : [partie 2, section 7](docs/02-supervision-et-logs.md#7-centralisation-des-logs-avec-graylog).

## Contrôles automatiques

À chaque modification, GitHub Actions vérifie Docker Compose, la configuration Prometheus, les trois règles d'alerte avec des tests, les tableaux de bord, les scripts et les images de la documentation.

## Prochaines étapes

- [ ] Ajouter un stockage partagé et tester la bascule HA
- [ ] Tester la restauration d'une sauvegarde
- [ ] Envoyer les alertes par e-mail
- [ ] Centraliser les logs de pfSense et de Windows Server
- [ ] Passer les interfaces en HTTPS

## Auteur

**Eddy Dumoni**, étudiant en Bac+3 Systèmes, Réseaux et Cloud Computing.

Les noms et logos cités appartiennent à leurs propriétaires respectifs.
