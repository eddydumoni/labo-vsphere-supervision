# Partie 2 : supervision et centralisation des logs

Prometheus, Grafana, Telegraf et Graylog sur Debian 13. Les fichiers de configuration sont dans le dossier [`supervision/`](../supervision).

## Sommaire

- [1. Présentation du projet](#1-présentation-du-projet)
- [2. Architecture](#2-architecture)
- [3. Préparation du serveur Debian](#3-préparation-du-serveur-debian)
- [4. Installation de la supervision](#4-installation-de-la-supervision)
- [5. Collecte des mesures des ESXi et de vCenter](#5-collecte-des-mesures-des-esxi-et-de-vcenter)
- [6. Tableaux de bord Grafana](#6-tableaux-de-bord-grafana)
- [7. Centralisation des logs avec Graylog](#7-centralisation-des-logs-avec-graylog)
- [8. Alertes et tests](#8-alertes-et-tests)
- [9. Exploitation et maintenance](#9-exploitation-et-maintenance)

## 1. Présentation du projet

Cette documentation décrit la mise en place d'un serveur de supervision pour le laboratoire VMware vSphere 7. Il répond à deux besoins : **surveiller** l'état et les performances des ESXi et de vCenter, et **centraliser les logs** au même endroit.

Chaque partie donne l'objectif, les étapes, les commandes ou les captures, puis la vérification. Les zones importantes des captures sont **encadrées en rouge**.

### 1.1 Points importants à démontrer

> [!NOTE]
> **Les six preuves essentielles**
>
> 1. Les cinq machines du labo sont surveillées en direct (figure [10](captures/supervision/10-g-vue.jpg)).
> 2. Les mesures des ESXi et de vCenter sont collectées avec un compte en **lecture seule** (figures [7](captures/supervision/07-perm-ok.jpg) et [9](captures/supervision/09-query.jpg)).
> 3. Une panne simulée déclenche bien une alerte (figures [30](captures/supervision/30-test-ko.jpg) et [31](captures/supervision/31-alerte.jpg)).
> 4. Les logs d'ESXi1 et d'ESXi2 arrivent dans Graylog (figure [28](captures/supervision/28-gl-esx.jpg)).
> 5. Les logs de vCenter arrivent dans Graylog (figure [29](captures/supervision/29-gl-vc.jpg)).
> 6. Tout redémarre seul après un redémarrage de Debian (section 8.3).

### 1.2 Rôle de chaque outil

| Outil | Version | Rôle |
| --- | --- | --- |
| Telegraf | 1.41.0 | Interroge vCenter et teste si chaque machine répond |
| node-exporter | 1.13.1 | Mesure le serveur Debian lui-même |
| Prometheus | 3.17.0 | Enregistre les mesures et calcule les alertes |
| Grafana | 13.4.1 | Affiche les mesures sous forme de tableaux de bord |
| Graylog | 7.2.3 | Reçoit les logs et permet de les rechercher |
| OpenSearch | 2.19.9 | Stocke les logs pour Graylog |
| MongoDB | 7.0.50 | Stocke les réglages de Graylog |

## 2. Architecture

![Architecture de la supervision : mesures en bleu, logs en orange](captures/supervision/01-schema.jpg)

*Figure 1 : Architecture de la supervision : mesures en bleu, logs en orange*

### 2.1 Adresses du laboratoire

Aucune adresse IP existante n'a été changée. L'adresse 192.168.1.103 de Debian, obtenue automatiquement au départ, a été rendue **fixe**.

| Machine | Adresse IP | Rôle dans la supervision |
| --- | --- | --- |
| pfSense | 192.168.1.1 | Surveillée (test de présence) |
| WS22 | 192.168.1.100 | Surveillée (test de présence) |
| Debian13 | 192.168.1.103 | Serveur de supervision et de logs |
| vCenter (vcenter.ed.loc) | 192.168.1.120 | Source des mesures, envoie ses logs |
| ESXi1 (esxi1.ed.loc) | 192.168.1.121 | Surveillé, envoie ses logs |
| ESXi2 (esxi2.ed.loc) | 192.168.1.122 | Surveillé, envoie ses logs |

### 2.2 Ports utilisés sur Debian

| Port | Service | Utilisation |
| --- | --- | --- |
| 3000 | Grafana | Tableaux de bord, avec mot de passe |
| 9000 | Graylog | Recherche des logs, avec mot de passe |
| 9090 | Prometheus | Mesures et alertes, sans mot de passe |
| 1514 (TCP et UDP) | Graylog | Port publié pour les logs, entrée active en TCP |

OpenSearch, MongoDB, Telegraf et node-exporter ne sont pas accessibles depuis le réseau du laboratoire.

## 3. Préparation du serveur Debian

**Objectif :** disposer d'un serveur Debian avec assez de mémoire, une adresse fixe et Docker.

### 3.1 Ressources de la machine virtuelle

Graylog et OpenSearch demandent beaucoup de mémoire. La mémoire a donc été répartie autrement entre deux machines virtuelles.

| Machine virtuelle | Avant | Après |
| --- | --- | --- |
| Debian13 | 2352 Mo | 5120 Mo |
| ESXi2 | 8192 Mo | 5120 Mo |

Debian13 dispose aussi de 2 processeurs et d'un disque de 80 Go.

### 3.2 Adresse IP fixe

Contenu ajouté dans `/etc/network/interfaces` :

```text
auto ens33
iface ens33 inet static
    address 192.168.1.103/24
    gateway 192.168.1.1
    dns-nameservers 192.168.1.1
```

Les noms du laboratoire ont été ajoutés dans `/etc/hosts` :

```text
192.168.1.120 vcenter.ed.loc vcenter
192.168.1.121 esxi1.ed.loc esxi1
192.168.1.122 esxi2.ed.loc esxi2
192.168.1.103 supervision.ed.loc
```

OpenSearch a besoin du réglage suivant, enregistré dans `/etc/sysctl.d/90-opensearch.conf` :

```text
vm.max_map_count=262144
```

### 3.3 Installation de Docker

Docker est installé depuis son dépôt officiel :

```text
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg \
  -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/debian trixie stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io \
  docker-compose-plugin
```

Résultat relevé sur le serveur :

```text
# docker --version
Docker version 29.10.2, build 57d3ebd
```

Résultat de `docker compose version` et de `systemctl is-enabled docker` :

```text
Docker Compose version v5.8.1
enabled
```

> [!TIP]
> **Vérification :** Docker est installé et démarre automatiquement avec Debian.

## 4. Installation de la supervision

**Objectif :** lancer tous les outils avec un seul fichier, `docker-compose.yml`, placé dans `/opt/supervision`.

### 4.1 Organisation des fichiers

| Fichier ou dossier | Contenu |
| --- | --- |
| docker-compose.yml | Liste des services, versions, ports et volumes |
| prometheus/ | Sources de mesures et règles d'alerte |
| telegraf/ | Collecte vCenter et test de présence des machines |
| grafana/ | Source de données et trois tableaux de bord |
| vcenter-ca.pem | Certificat qui permet de vérifier l'identité de vCenter |
| .env et secrets/ | Mots de passe, jamais écrits dans les autres fichiers |

> [!IMPORTANT]
> **Sécurité des mots de passe**
>
> Les mots de passe ne figurent ni dans cette documentation, ni dans `docker-compose.yml`. Celui de Graylog est stocké sous forme d'empreinte SHA-256.

### 4.2 Démarrage des services

```text
cd /opt/supervision
docker compose config -q
docker compose up -d
docker compose ps
```

La commande `docker compose config -q` vérifie le fichier avant le démarrage. Résultat relevé de `docker compose ps` :

```text
SERVICE         IMAGE                                 STATUS
grafana         grafana/grafana:13.4.1                Up 23 minutes
graylog         graylog/graylog:7.2.3                 Up 27 minutes (healthy)
mongodb         mongo:7.0.50                          Up 29 minutes
node-exporter   prom/node-exporter:v1.13.1            Up 10 minutes
opensearch      opensearchproject/opensearch:2.19.9   Up 29 minutes
prometheus      prom/prometheus:v3.17.0               Up 10 minutes
telegraf        telegraf:1.41.0                       Up 12 minutes
telegraf-etat   telegraf:1.41.0                       Up 6 minutes
```

### 4.3 Accès aux interfaces web

| Interface | Adresse | Compte |
| --- | --- | --- |
| Grafana | http://192.168.1.103:3000 | admin |
| Graylog | http://192.168.1.103:9000 | admin |
| Prometheus | http://192.168.1.103:9090 | aucun |

![Page de connexion de Grafana](captures/supervision/02-g-login.jpg)

*Figure 2 : Page de connexion de Grafana*

![Page de connexion de Graylog](captures/supervision/03-gl-login.jpg)

*Figure 3 : Page de connexion de Graylog*

> [!TIP]
> **Vérification :** Les huit services sont démarrés et les trois interfaces web répondent.

## 5. Collecte des mesures des ESXi et de vCenter

**Objectif :** permettre à Telegraf de lire les mesures de vCenter, sans lui donner le droit de modifier quoi que ce soit.

### 5.1 Création du compte de supervision

1. Dans vSphere Client, ouvrir **Administration > Single Sign-On > Utilisateurs et groupes**.
2. Choisir le domaine `vsphere.local`, puis cliquer sur **Ajouter**.
3. Créer l'utilisateur `supervision` avec un mot de passe fort.

![Création du compte supervision dans vCenter](captures/supervision/04-form-user.jpg)

*Figure 4 : Création du compte supervision dans vCenter*

### 5.2 Attribution du rôle Lecture seule

1. Ouvrir **Administration > Contrôle d'accès > Autorisations globales**, puis cliquer sur **Ajouter**.
2. Choisir l'utilisateur `supervision` et le rôle **Lecture seule**.
3. Cocher **Propager vers les enfants**, puis valider.

![Page Autorisations globales de vCenter](captures/supervision/05-perm-page.jpg)

*Figure 5 : Page Autorisations globales de vCenter*

![Rôle Lecture seule attribué au compte supervision](captures/supervision/06-perm-form.jpg)

*Figure 6 : Rôle Lecture seule attribué au compte supervision*

![Le compte supervision apparaît avec le rôle Lecture seule](captures/supervision/07-perm-ok.jpg)

*Figure 7 : Le compte supervision apparaît avec le rôle Lecture seule*

> [!IMPORTANT]
> **Point à retenir**
>
> Le rôle proposé par défaut est **Administrateur**. Il faut bien le remplacer par **Lecture seule** : si le mot de passe de supervision est volé, personne ne pourra modifier l'infrastructure avec ce compte.

### 5.3 Vérification dans Prometheus

![Toutes les sources de mesures sont à l'état UP](captures/supervision/08-targets.jpg)

*Figure 8 : Toutes les sources de mesures sont à l'état UP*

![Mémoire utilisée par ESXi1 et ESXi2, lue dans Prometheus](captures/supervision/09-query.jpg)

*Figure 9 : Mémoire utilisée par ESXi1 et ESXi2, lue dans Prometheus*

> [!TIP]
> **Vérification :** Les quatre sources sont à l'état UP. Prometheus reçoit les mesures des deux ESXi du cluster CLUSTER1.

## 6. Tableaux de bord Grafana

**Objectif :** voir l'état du laboratoire d'un seul coup d'œil. Les trois tableaux de bord sont dans le dossier **Labo vSphere** et se mettent à jour toutes les 30 secondes.

### 6.1 Vue d'ensemble

Ce tableau affiche l'état des cinq machines, puis le processeur, la mémoire, le réseau et le stockage des ESXi.

![Vue d'ensemble : cinq machines en ligne, processeur et mémoire des ESXi](captures/supervision/10-g-vue.jpg)

*Figure 10 : Vue d'ensemble : cinq machines en ligne, processeur et mémoire des ESXi*

![Suite de la vue d'ensemble : réseau des ESXi et stockage](captures/supervision/11-g-vue2.jpg)

*Figure 11 : Suite de la vue d'ensemble : réseau des ESXi et stockage*

> [!IMPORTANT]
> **Mémoire d'ESXi1**
>
> ESXi1 utilise environ 86 % de sa mémoire, car il héberge vCenter. La jauge est orange : c'est un point à surveiller.

### 6.2 Machines virtuelles

![Processeur, mémoire, réseau et disque de la machine virtuelle VCENTER](captures/supervision/12-g-vm.jpg)

*Figure 12 : Processeur, mémoire, réseau et disque de la machine virtuelle VCENTER*

Seules les machines virtuelles allumées envoient des mesures. Au moment de la capture, il s'agit de VCENTER.

### 6.3 Serveur de supervision

![Mesures du serveur Debian13](captures/supervision/13-g-deb.jpg)

*Figure 13 : Mesures du serveur Debian13*

> [!TIP]
> **Vérification :** Les trois tableaux de bord affichent des valeurs réelles.

## 7. Centralisation des logs avec Graylog

**Objectif :** recevoir les logs d'ESXi1, d'ESXi2 et de vCenter sur un seul serveur, avec le protocole syslog en TCP sur le port 1514.

### 7.1 Création de l'entrée Syslog dans Graylog

1. Ouvrir **System > Inputs** et choisir **Syslog TCP**.
2. Cliquer sur **Launch new input**, saisir le titre et le port **1514**.
3. Terminer l'assistant, puis cliquer sur **Start Input**.

![Choix du type d'entrée dans Graylog](captures/supervision/14-gl-type.jpg)

*Figure 14 : Choix du type d'entrée dans Graylog*

![Entrée « Logs ESXi et vCenter » sur le port 1514](captures/supervision/15-gl-form.jpg)

*Figure 15 : Entrée « Logs ESXi et vCenter » sur le port 1514*

![Démarrage de l'entrée avec l'assistant](captures/supervision/16-gl-launch.jpg)

*Figure 16 : Démarrage de l'entrée avec l'assistant*

![L'entrée est démarrée](captures/supervision/17-gl-started.jpg)

*Figure 17 : L'entrée est démarrée*

![Entrée à l'état Running, qui reçoit des messages](captures/supervision/18-gl-input.jpg)

*Figure 18 : Entrée à l'état Running, qui reçoit des messages*

> [!IMPORTANT]
> **Point à retenir**
>
> Tant que l'assistant n'est pas terminé, l'entrée reste à l'état **Setup** et ne reçoit aucun message.

### 7.2 Envoi des logs des ESXi

Ces étapes sont faites sur les deux hôtes, dans leur interface web.

1. Ouvrir **Gérer > Système > Paramètres avancés** et rechercher `Syslog.global.logHost`.
2. Cliquer sur **Modifier l'option** et saisir `tcp://192.168.1.103:1514`.
3. Ouvrir **Mise en réseau > Règles du pare-feu** et rechercher `syslog`.
4. Sélectionner la règle, puis cliquer sur **Actions > Activer**.

![Paramètre Syslog.global.logHost avant modification](captures/supervision/19-esx-param.jpg)

*Figure 19 : Paramètre Syslog.global.logHost avant modification*

![Saisie de l'adresse de Graylog](captures/supervision/20-esx-val.jpg)

*Figure 20 : Saisie de l'adresse de Graylog*

![Paramètre enregistré sur ESXi1](captures/supervision/21-esx1-ok.jpg)

*Figure 21 : Paramètre enregistré sur ESXi1*

![Paramètre enregistré sur ESXi2](captures/supervision/22-esx2-ok.jpg)

*Figure 22 : Paramètre enregistré sur ESXi2*

![La règle de pare-feu syslog est désactivée au départ](captures/supervision/23-fw-avant.jpg)

*Figure 23 : La règle de pare-feu syslog est désactivée au départ*

![Règle syslog activée sur ESXi1](captures/supervision/24-fw1-ok.jpg)

*Figure 24 : Règle syslog activée sur ESXi1*

![Règle syslog activée sur ESXi2](captures/supervision/25-fw2-ok.jpg)

*Figure 25 : Règle syslog activée sur ESXi2*

> [!IMPORTANT]
> **Problème rencontré**
>
> Sans la règle de pare-feu, **aucun log n'arrivait**, même avec la bonne adresse. La règle « syslog » autorise uniquement l'envoi vers l'extérieur (ports 514 et 1514). Elle n'ouvre aucun port en entrée.

### 7.3 Envoi des logs de vCenter

1. Se connecter à l'administration de vCenter : `https://vcenter.ed.loc:5480`.
2. Ouvrir **Syslog**, puis cliquer sur **Configurer**.
3. Saisir `192.168.1.103`, le protocole **TCP** et le port **1514**.

![Configuration du transfert des logs de vCenter](captures/supervision/26-vc-form.jpg)

*Figure 26 : Configuration du transfert des logs de vCenter*

![Graylog est accessible depuis vCenter](captures/supervision/27-vc-ok.jpg)

*Figure 27 : Graylog est accessible depuis vCenter*

### 7.4 Vérification de la réception

![Logs d'ESXi1 et d'ESXi2 reçus dans Graylog (recherche source:esxi*)](captures/supervision/28-gl-esx.jpg)

*Figure 28 : Logs d'ESXi1 et d'ESXi2 reçus dans Graylog (recherche source:esxi*)*

![Logs de vCenter reçus dans Graylog (recherche source:vcenter)](captures/supervision/29-gl-vc.jpg)

*Figure 29 : Logs de vCenter reçus dans Graylog (recherche source:vcenter)*

Au premier envoi, vCenter a transmis environ 300 000 anciens messages en une fois. Le débit est ensuite redescendu à environ 2 000 messages par minute.

### 7.5 Recherches utiles

| Recherche | Résultat |
| --- | --- |
| source:esxi1* | Logs d'ESXi1 seulement |
| source:vcenter | Logs de vCenter seulement |
| source:esxi* AND error | Messages des ESXi qui contiennent « error » |
| source:vcenter AND "login" | Messages de vCenter liés aux connexions |

> [!TIP]
> **Vérification :** Les trois sources, ESXi1, ESXi2 et vCenter, envoient leurs logs à Graylog.

## 8. Alertes et tests

### 8.1 Règles d'alerte

| Alerte | Condition | Délai |
| --- | --- | --- |
| MachineInjoignable | Une machine ne répond plus | 2 minutes |
| CollecteArretee | Une source de mesures ne répond plus | 2 minutes |
| MemoireESXiHaute | Mémoire d'un ESXi au-dessus de 90 % | 10 minutes |

Le délai évite de déclencher une alerte pour une coupure de quelques secondes.

### 8.2 Test d'une panne

Pour ne pas arrêter une vraie machine, une fausse machine nommée `TEST-ALERTE` a été ajoutée. Elle pointe vers un port fermé.

![La fausse machine passe HORS LIGNE dans Grafana](captures/supervision/30-test-ko.jpg)

*Figure 30 : La fausse machine passe HORS LIGNE dans Grafana*

![L'alerte MachineInjoignable est déclenchée dans Prometheus](captures/supervision/31-alerte.jpg)

*Figure 31 : L'alerte MachineInjoignable est déclenchée dans Prometheus*

Sur la figure [30](captures/supervision/30-test-ko.jpg), chaque ESXi apparaît deux fois, car il venait d'être renommé : l'ancienne série porte encore son adresse IP. Ces doublons disparaissent ensuite.

> [!TIP]
> **Vérification :** L'alerte s'est déclenchée après le délai de 2 minutes, puis s'est éteinte une fois la fausse machine retirée.

### 8.3 Test de redémarrage

Le serveur Debian a été redémarré pour vérifier que tout revient sans intervention.

| Interface | Délai après l'ordre de redémarrage |
| --- | --- |
| Prometheus | 42 secondes |
| Grafana | 61 secondes |
| Graylog | 111 secondes |

> [!TIP]
> **Vérification :** Les huit services sont revenus seuls. Les quatre sources de mesures sont à l'état UP et les logs des ESXi et de vCenter arrivent de nouveau.

### 8.4 Bilan des tests

| Test | Résultat observé | Bilan |
| --- | --- | --- |
| Présence des cinq machines | Toutes EN LIGNE | Réussi |
| Mesures des ESXi et de VCENTER | Valeurs réelles dans Grafana | Réussi |
| Logs d'ESXi1 et d'ESXi2 | Messages reçus dans Graylog | Réussi |
| Logs de vCenter | Messages reçus dans Graylog | Réussi |
| Déclenchement d'une alerte | Alerte MachineInjoignable | Réussi |
| Fin de l'alerte | Alerte éteinte après le test | Réussi |
| Redémarrage de Debian | Services relancés seuls | Réussi |
| Alerte de mémoire ESXi | Seuil de 90 % non atteint | Non testé |
| Arrêt d'une vraie machine | Remplacé par une fausse machine | Non testé |

## 9. Exploitation et maintenance

### 9.1 Commandes utiles

Toutes les commandes se lancent en `root`, depuis `/opt/supervision`.

| Commande | Effet |
| --- | --- |
| docker compose ps | Affiche l'état des services |
| docker compose logs --tail 50 graylog | Affiche les derniers messages de Graylog |
| docker compose restart telegraf | Redémarre un service |
| docker compose stop | Arrête tous les services |
| docker compose up -d | Démarre tous les services |
| df -h / | Affiche la place libre sur le disque |
| free -m | Affiche la mémoire disponible |

### 9.2 Durée de conservation

| Données | Conservation | Suppression |
| --- | --- | --- |
| Mesures (Prometheus) | 30 jours ou 5 Go au maximum | Automatique |
| Logs (Graylog) | 30 à 40 jours | Automatique |

Après l'installation, le disque de Debian est utilisé à 15 %, avec 62 Go libres. La place libre est à contrôler pendant les premières semaines.

### 9.3 Dépannage

| Problème | Vérification |
| --- | --- |
| Aucun log d'un ESXi | Paramètre Syslog.global.logHost et règle de pare-feu syslog |
| Aucune mesure des ESXi | Compte supervision, rôle Lecture seule et mot de passe |
| Machine HORS LIGNE | Machine allumée et réseau joignable |
| Graylog ne s'ouvre pas | Attendre quelques minutes, puis lire ses messages |
| Erreur « Permission denied » dans Telegraf | Rôle Lecture seule absent ou non propagé |

### 9.4 Limites actuelles

- Les alertes s'affichent dans Prometheus, mais **aucun e-mail n'est envoyé**.
- Prometheus n'a pas de mot de passe et les interfaces sont en HTTP. C'est acceptable dans un laboratoire isolé, mais pas en production.
- Les logs circulent sans chiffrement entre les machines et Graylog.
- Les logs de pfSense et de WS22 ne sont pas centralisés. Ces deux machines ont seulement un test de présence.
- Debian utilise entre 70 et 80 % de sa mémoire. Il faudrait l'augmenter avant d'ajouter d'autres outils.

### 9.5 Améliorations possibles

- Envoyer les alertes par e-mail.
- Ajouter les logs de pfSense et de WS22.
- Activer HTTPS et protéger Prometheus par un mot de passe.
- Sauvegarder le dossier `/opt/supervision` et les volumes Docker.
