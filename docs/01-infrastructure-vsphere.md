# Partie 1 : infrastructure VMware vSphere 7

ESXi, vCenter, cluster, DRS, vMotion et haute disponibilité. Chaque étape est suivie de sa capture et de sa vérification.

## Sommaire

- [1. Présentation du projet](#1-présentation-du-projet)
- [2. Installation et configuration de base des ESXi](#2-installation-et-configuration-de-base-des-esxi)
- [3. Configuration web : heure, stockage et réseau](#3-configuration-web--heure-stockage-et-réseau)
- [4. Utilisateur local et accès SSH](#4-utilisateur-local-et-accès-ssh)
- [5. vCenter Server](#5-vcenter-server)
- [6. Cluster vSphere](#6-cluster-vsphere)
- [7. DRS : répartition automatique de la charge](#7-drs--répartition-automatique-de-la-charge)
- [8. vMotion : migration à chaud](#8-vmotion--migration-à-chaud)
- [9. vSphere HA : haute disponibilité](#9-vsphere-ha--haute-disponibilité)
- [10. Incident rencontré et solution](#10-incident-rencontré-et-solution)
- [11. Bilan](#11-bilan)

## 1. Présentation du projet

Ce document présente la mise en place d'une infrastructure de virtualisation **VMware vSphere 7** dans VMware Workstation Pro. Deux hyperviseurs ESXi sont administrés par un serveur vCenter, puis réunis dans un cluster qui utilise DRS, vMotion et vSphere HA.

Chaque partie suit le même plan : l'objectif, les étapes réalisées, les captures d'écran et la vérification. Les zones importantes sont **encadrées en rouge** sur les captures.

### 1.1 Points importants à démontrer

> [!NOTE]
> **Les sept preuves essentielles**
>
> 1. Les deux ESXi sont connectés à vCenter dans `CLUSTER1` (figure [28](captures/vsphere/28-hosts.jpg)).
> 2. SSH répond sur les deux hôtes (section 4.3).
> 3. Le réseau vMotion est séparé du réseau de gestion (figures [13](captures/vsphere/13-vs1-1.jpg) et [14](captures/vsphere/14-vs1-2.jpg)).
> 4. DRS place la machine virtuelle automatiquement (figure [43](captures/vsphere/43-drs-hist.jpg)).
> 5. Le pool `Test_Pool_Res` réserve 1 500 MHz et contient la VM de test (figure [37](captures/vsphere/37-pool-ok.jpg)).
> 6. La VM allumée est migrée à chaud d'un hôte à l'autre, dans les deux sens (figures [50](captures/vsphere/50-mig1-ok.jpg), [60](captures/vsphere/60-m-ok.jpg) et [61](captures/vsphere/61-m-after.jpg)).
> 7. vSphere HA est actif, avec un hôte principal et un hôte secondaire (figure [66](captures/vsphere/66-ha-sum.jpg)).

### 1.2 Architecture du laboratoire

| Machine | Adresse IP | Rôle |
| --- | --- | --- |
| pfSense | 192.168.1.1 | Passerelle du réseau |
| WS22 | 192.168.1.100 | Windows Server 2022, poste d'administration |
| VCENTER (vcenter.ed.loc) | 192.168.1.120 | vCenter Server 7, installé sur ESXi1 |
| ESXi1 (esxi1.ed.loc) | 192.168.1.121 | Hyperviseur, 2 processeurs, 16 Go de mémoire |
| ESXi2 (esxi2.ed.loc) | 192.168.1.122 | Hyperviseur, 2 processeurs, 8 Go de mémoire |
| vMotion ESXi1 (vmk1) | 192.168.2.11 | Réseau réservé aux migrations |
| vMotion ESXi2 (vmk1) | 192.168.2.12 | Réseau réservé aux migrations |

Le réseau **192.168.1.0/24** sert à la gestion. Le réseau **192.168.2.0/24** est réservé à vMotion, afin que les migrations ne perturbent pas l'administration.

## 2. Installation et configuration de base des ESXi

**Objectif :** disposer de deux hyperviseurs ESXi 7 accessibles depuis un navigateur, avec une adresse IP fixe.

1. Installer ESXi 7.0 Update 3 sur les deux machines virtuelles créées dans VMware Workstation.
2. Depuis la console de chaque hôte (touche F2), définir l'adresse IP fixe, la passerelle et le nom d'hôte.
3. Se connecter à l'interface web : `https://esxi1.ed.loc` et `https://esxi2.ed.loc`.

L'installation a été réalisée avant la séance de tests du 24/12/2026. Les captures montrent donc le résultat, et non l'assistant d'installation.

![ESXi1 en version 7.0 Update 3, connecté à vCenter (192.168.1.120)](captures/vsphere/01-esxi1-host.jpg)

*Figure 1 : ESXi1 en version 7.0 Update 3, connecté à vCenter (192.168.1.120)*

![ESXi2 en version 7.0 Update 3, connecté à vCenter (192.168.1.120)](captures/vsphere/02-esxi2-host.jpg)

*Figure 2 : ESXi2 en version 7.0 Update 3, connecté à vCenter (192.168.1.120)*

> [!TIP]
> **Vérification :** Les deux hôtes sont à l'état « Normal (connecté à vCenter Server sur 192.168.1.120) ».

## 3. Configuration web : heure, stockage et réseau

### 3.1 Synchronisation de l'heure (NTP)

**Objectif :** garder la même heure sur tous les serveurs. Un décalage peut provoquer des erreurs de certificat, d'authentification ou de cluster.

1. Ouvrir **Gérer > Système > Date et heure > Modifier les paramètres NTP**.
2. Saisir le serveur `fr.pool.ntp.org`.
3. Dans l'onglet **Services**, démarrer `ntpd`.

![Service NTP en cours d'exécution sur ESXi1](captures/vsphere/03-ntp1.jpg)

*Figure 3 : Service NTP en cours d'exécution sur ESXi1*

![Service NTP en cours d'exécution sur ESXi2](captures/vsphere/04-ntp2.jpg)

*Figure 4 : Service NTP en cours d'exécution sur ESXi2*

![Service ntpd démarré dans la liste des services d'ESXi1](captures/vsphere/05-ntpd1.jpg)

*Figure 5 : Service ntpd démarré dans la liste des services d'ESXi1*

### 3.2 Banques de données

**Objectif :** disposer d'un espace de stockage au format VMFS 6 sur chaque hôte pour y placer les machines virtuelles.

![Banque de données DATA (1) d'ESXi1 : 209,75 Go en VMFS 6](captures/vsphere/06-store1.jpg)

*Figure 6 : Banque de données DATA (1) d'ESXi1 : 209,75 Go en VMFS 6*

![Banque de données DATA d'ESXi2 : 99,75 Go en VMFS 6](captures/vsphere/07-store2.jpg)

*Figure 7 : Banque de données DATA d'ESXi2 : 99,75 Go en VMFS 6*

> [!IMPORTANT]
> **Point à retenir**
>
> Ces deux banques de données sont **locales** : chaque hôte ne voit que la sienne. C'est pourquoi la migration doit déplacer à la fois le calcul et le stockage (partie 8).

### 3.3 Cartes réseau et commutateurs virtuels

**Objectif :** séparer le trafic de gestion et le trafic vMotion sur deux commutateurs virtuels, avec une carte réseau physique pour chacun.

| Commutateur | Carte physique | ESXi1 | ESXi2 |
| --- | --- | --- | --- |
| vSwitch0 (gestion) | vmnic0 | 192.168.1.121 | 192.168.1.122 |
| vSwitch1 (vMotion) | vmnic1 | 192.168.2.11 | 192.168.2.12 |

![Cartes réseau physiques d'ESXi1 : vmnic0 et vmnic1 à 10 Gbit/s](captures/vsphere/08-nic1.jpg)

*Figure 8 : Cartes réseau physiques d'ESXi1 : vmnic0 et vmnic1 à 10 Gbit/s*

![Cartes réseau physiques d'ESXi2 : vmnic0, vmnic1 et vmnic2 (cette dernière n'est pas utilisée)](captures/vsphere/09-nic2.jpg)

*Figure 9 : Cartes réseau physiques d'ESXi2 : vmnic0, vmnic1 et vmnic2 (cette dernière n'est pas utilisée)*

![Groupes de ports d'ESXi1 : VMs, Management Network et VMotion](captures/vsphere/10-pg1.jpg)

*Figure 10 : Groupes de ports d'ESXi1 : VMs, Management Network et VMotion*

![vSwitch0 d'ESXi1 : gestion et machines virtuelles sur vmnic0](captures/vsphere/11-vs0-1.jpg)

*Figure 11 : vSwitch0 d'ESXi1 : gestion et machines virtuelles sur vmnic0*

![vSwitch0 d'ESXi2 : gestion sur vmnic0](captures/vsphere/12-vs0-2.jpg)

*Figure 12 : vSwitch0 d'ESXi2 : gestion sur vmnic0*

![vSwitch1 d'ESXi1 : réseau vMotion 192.168.2.11 sur vmnic1](captures/vsphere/13-vs1-1.jpg)

*Figure 13 : vSwitch1 d'ESXi1 : réseau vMotion 192.168.2.11 sur vmnic1*

![vSwitch1 d'ESXi2 : réseau vMotion 192.168.2.12 sur vmnic1](captures/vsphere/14-vs1-2.jpg)

*Figure 14 : vSwitch1 d'ESXi2 : réseau vMotion 192.168.2.12 sur vmnic1*

> [!TIP]
> **Vérification :** Sur les deux hôtes, `vmnic0` porte la gestion et `vmnic1` porte vMotion.

> [!IMPORTANT]
> **Écarts avec le plan initial**
>
> Le plan initial place le groupe de ports `VMs` sur `vSwitch1`. C'est le cas sur ESXi2. Sur ESXi1, `VMs` est resté sur `vSwitch0`, car vCenter (192.168.1.120) utilise ce groupe : le déplacer couperait son accès au réseau.
>
> Le plan initial propose aussi deux cartes sur `vSwitch1`. Une seule est utilisée, car `vmnic2` d'ESXi2 est reliée à un autre réseau virtuel et ESXi1 n'a que deux cartes.

### 3.4 Démarrage automatique des machines virtuelles

Le démarrage automatique permet de relancer les VM lorsque l'hôte démarre. Il est **incompatible avec vSphere HA** : dès qu'un hôte fait partie d'un cluster HA, vSphere désactive cette fonction. Elle n'est donc pas configurée ici, car HA est activé dans la partie 9.

![Message de vSphere : le démarrage automatique est désactivé dans un cluster HA](captures/vsphere/15-autostart.jpg)

*Figure 15 : Message de vSphere : le démarrage automatique est désactivé dans un cluster HA*

## 4. Utilisateur local et accès SSH

### 4.1 Création de l'utilisateur user1

**Objectif :** éviter d'utiliser le compte `root` pour l'administration courante en créant un compte local dédié.

1. Ouvrir **Gérer > Sécurité et utilisateurs > Utilisateurs > Ajouter un utilisateur**.
2. Saisir le nom `user1`, la description « Compte Admin » et un mot de passe.
3. Ouvrir **Hôte > Actions > Autorisations > Ajouter un utilisateur**.
4. Choisir `user1` et lui donner le rôle **Administrateur**.
5. Répéter les mêmes étapes sur le second hôte.

![Création du compte user1 sur ESXi1](captures/vsphere/16-form-user.jpg)

*Figure 16 : Création du compte user1 sur ESXi1*

![Compte user1 présent sur ESXi1](captures/vsphere/17-users1.jpg)

*Figure 17 : Compte user1 présent sur ESXi1*

![Compte user1 présent sur ESXi2](captures/vsphere/18-users2.jpg)

*Figure 18 : Compte user1 présent sur ESXi2*

![Attribution du rôle Administrateur à user1 sur ESXi2](captures/vsphere/19-role.jpg)

*Figure 19 : Attribution du rôle Administrateur à user1 sur ESXi2*

![Vérification sur ESXi1 : user1 possède le rôle Administrateur](captures/vsphere/20-perm1.jpg)

*Figure 20 : Vérification sur ESXi1 : user1 possède le rôle Administrateur*

![Vérification sur ESXi2 : user1 possède le rôle Administrateur](captures/vsphere/21-perm2.jpg)

*Figure 21 : Vérification sur ESXi2 : user1 possède le rôle Administrateur*

Le compte `root` a ensuite été déconnecté, puis `user1` a été utilisé pour ouvrir une session sur chaque hôte.

![Connexion réussie sur ESXi1 : user1@esxi1.ed.loc](captures/vsphere/22-login1.jpg)

*Figure 22 : Connexion réussie sur ESXi1 : user1@esxi1.ed.loc*

![Connexion réussie sur ESXi2 : user1@esxi2.ed.loc](captures/vsphere/23-login2.jpg)

*Figure 23 : Connexion réussie sur ESXi2 : user1@esxi2.ed.loc*

> [!TIP]
> **Vérification :** Le compte `user1` peut se connecter à l'interface web des deux hôtes.

### 4.2 Activation de SSH

**Objectif :** permettre l'administration des hôtes en ligne de commande.

Trois méthodes existent : la console de l'hôte, l'interface web d'ESXi et vCenter. La méthode utilisée ici est l'interface web d'ESXi.

1. Ouvrir **Gérer > Services**.
2. Sélectionner le service `TSM-SSH`, puis cliquer sur **Démarrer**.

> [!IMPORTANT]
> **Sécurité**
>
> SSH est utile pour l'administration et le dépannage. En production, il doit être désactivé lorsqu'il n'est pas nécessaire, comme le rappelle l'avertissement jaune d'ESXi.

![Service TSM-SSH en cours d'exécution sur ESXi1](captures/vsphere/24-ssh1.jpg)

*Figure 24 : Service TSM-SSH en cours d'exécution sur ESXi1*

![Service TSM-SSH en cours d'exécution sur ESXi2](captures/vsphere/25-ssh2.jpg)

*Figure 25 : Service TSM-SSH en cours d'exécution sur ESXi2*

### 4.3 Test de l'accès SSH

Une connexion au port 22 de chaque hôte a été ouverte depuis le poste physique. Les deux serveurs ont répondu avec leur bannière SSH :

```text
192.168.1.121 port 22 ouvert : SSH-2.0-OpenSSH_8.8
192.168.1.122 port 22 ouvert : SSH-2.0-OpenSSH_8.8
```

> [!TIP]
> **Vérification :** Le service SSH est joignable sur les deux hôtes. Pour ouvrir une session : `ssh user1@192.168.1.121`.

## 5. vCenter Server

**Objectif :** administrer les deux ESXi depuis une seule console. vCenter est installé sous forme d'appliance virtuelle sur ESXi1.

1. Déployer l'appliance (étape 1) : hôte cible ESXi1, stockage DATA avec disque dynamique, réseau VMs, adresse fixe 192.168.1.120.
2. Configurer l'appliance (étape 2) : domaine d'authentification unique `vsphere.local`.
3. Se connecter à `https://vcenter.ed.loc`, créer un centre de données et y ajouter les deux hôtes.

### 5.1 Licences

![vCenter fonctionne avec une licence d'évaluation, valable jusqu'au 20/01/2027](captures/vsphere/26-licvc.jpg)

*Figure 26 : vCenter fonctionne avec une licence d'évaluation, valable jusqu'au 20/01/2027*

> [!IMPORTANT]
> **Point à surveiller**
>
> La licence vSphere des hôtes n'a pas de date d'expiration, mais **vCenter est en mode évaluation jusqu'au 20/01/2027**. Il faut lui attribuer une licence avant cette date pour continuer à administrer le cluster.

## 6. Cluster vSphere

**Objectif :** regrouper les deux hôtes pour mettre leurs ressources en commun et utiliser DRS et HA.

1. Faire un clic droit sur **Datacenter > Nouveau cluster** et saisir le nom `CLUSTER1`.
2. Ajouter les hôtes 192.168.1.121 et 192.168.1.122.
3. Vérifier que les deux hôtes sont à l'état « Connecté ».

![Démarrage rapide du cluster : CLUSTER1 est créé et les deux hôtes sont ajoutés (capture du 21/11/2026)](captures/vsphere/27-u-add.jpg)

*Figure 27 : Démarrage rapide du cluster : CLUSTER1 est créé et les deux hôtes sont ajoutés (capture du 21/11/2026)*

![Les deux hôtes sont connectés dans CLUSTER1](captures/vsphere/28-hosts.jpg)

*Figure 28 : Les deux hôtes sont connectés dans CLUSTER1*

Le statut « Alerte » affiché à côté des hôtes est expliqué dans la partie 10.

## 7. DRS : répartition automatique de la charge

**DRS** (Distributed Resource Scheduler) surveille la charge des hôtes, place les machines virtuelles au démarrage et les déplace avec vMotion si un hôte est trop chargé.

### 7.1 Activation de DRS et de DPM

1. Ouvrir **CLUSTER1 > Configurer > vSphere DRS > Modifier** et activer DRS.
2. Choisir le niveau **Entièrement automatisé**.
3. Dans **Gestion de l'alimentation**, activer DPM avec le niveau **Manuelle**.

![Fenêtre de configuration de DRS avant son activation](captures/vsphere/29-drs-on.jpg)

*Figure 29 : Fenêtre de configuration de DRS avant son activation*

![Réglage de DPM : niveau « Manuelle », avant de cocher la case Activer](captures/vsphere/30-dpm.jpg)

*Figure 30 : Réglage de DPM : niveau « Manuelle », avant de cocher la case Activer*

![DRS est actif et entièrement automatisé, DPM est en mode manuel](captures/vsphere/31-drs-ok.jpg)

*Figure 31 : DRS est actif et entièrement automatisé, DPM est en mode manuel*

**DPM** (Distributed Power Management) peut éteindre un hôte peu utilisé. Le mode manuel se limite à des recommandations : aucun hôte n'est éteint sans accord.

### 7.2 Exclusion de vCenter

La VM `VCENTER` pilote le cluster et a besoin de 12 Go de mémoire, alors qu'ESXi2 n'en possède que 8. Elle est donc exclue de DRS pour rester sur ESXi1.

![Choix du niveau d'automatisation DRS pour une VM](captures/vsphere/32-ovr.jpg)

*Figure 32 : Choix du niveau d'automatisation DRS pour une VM*

![DRS est désactivé pour la VM VCENTER](captures/vsphere/33-ovr-ok.jpg)

*Figure 33 : DRS est désactivé pour la VM VCENTER*

### 7.3 Pool de ressources

**Objectif :** garantir une puissance minimale à un groupe de machines virtuelles.

1. Faire un clic droit sur **CLUSTER1 > Nouveau pool de ressources**.
2. Saisir le nom `Test_Pool_Res` et réserver **1 500 MHz** de processeur.
3. Faire un clic droit sur la VM, choisir **Migrer > Modifier uniquement la ressource de calcul**, puis sélectionner le pool.

![Création de Test_Pool_Res avec une réservation de 1 500 MHz](captures/vsphere/34-pool.jpg)

*Figure 34 : Création de Test_Pool_Res avec une réservation de 1 500 MHz*

![Sélection du pool dans l'assistant de migration](captures/vsphere/35-pool-mig.jpg)

*Figure 35 : Sélection du pool dans l'assistant de migration*

![Récapitulatif avant le déplacement de la VM dans le pool](captures/vsphere/36-pool-fin.jpg)

*Figure 36 : Récapitulatif avant le déplacement de la VM dans le pool*

![La VM est dans le pool et la réservation est de 1 500 MHz](captures/vsphere/37-pool-ok.jpg)

*Figure 37 : La VM est dans le pool et la réservation est de 1 500 MHz*

L'avertissement de compatibilité concerne le lecteur CD de la VM, qui pointe vers une image ISO stockée sur ESXi1. Le lecteur est déconnecté : l'avertissement n'est pas bloquant.

### 7.4 Groupes et règle d'affinité

**Objectif :** contrôler sur quels hôtes une machine virtuelle a le droit de fonctionner.

1. Créer le groupe de VM `GroupeVM`, qui contient `VM-TEST-VMotion`.
2. Créer le groupe d'hôtes `GroupeHotes`, qui contient les deux ESXi.
3. Créer `Règle1`, de type **Machines virtuelles aux hôtes**, avec l'option « Doit s'exécuter sur des hôtes en groupe ».

![Création de GroupeHotes : choix du type « Groupe d'hôtes »](captures/vsphere/38-grp.jpg)

*Figure 38 : Création de GroupeHotes : choix du type « Groupe d'hôtes »*

![GroupeVM et GroupeHotes sont créés](captures/vsphere/39-grp-ok.jpg)

*Figure 39 : GroupeVM et GroupeHotes sont créés*

![Création de Règle1](captures/vsphere/40-rule.jpg)

*Figure 40 : Création de Règle1*

![Règle1 est active et ne présente aucun conflit](captures/vsphere/41-rule-ok.jpg)

*Figure 41 : Règle1 est active et ne présente aucun conflit*

### 7.5 Test de DRS

DRS a été lancé manuellement avec le bouton **Exécuter DRS maintenant**. Aucune recommandation n'est apparue : la charge ne justifiait aucun déplacement.

![Exécution manuelle de DRS : aucune recommandation nécessaire](captures/vsphere/42-drs-run.jpg)

*Figure 42 : Exécution manuelle de DRS : aucune recommandation nécessaire*

L'historique montre que DRS a choisi lui-même l'hôte à chaque démarrage de la VM : ESXi1 à 13 h 40, puis ESXi2 à 14 h 08.

![Historique DRS : deux placements automatiques](captures/vsphere/43-drs-hist.jpg)

*Figure 43 : Historique DRS : deux placements automatiques*

> [!TIP]
> **Vérification :** DRS fonctionne : il a placé la VM de test sur deux hôtes différents, sans intervention.

## 8. vMotion : migration à chaud

**vMotion** déplace une machine virtuelle **allumée** d'un hôte à un autre, sans l'arrêter. Comme le stockage n'est pas partagé, la migration déplace ici le calcul **et** le stockage.

### 8.1 Préparation du réseau vMotion

1. Sur chaque hôte, ajouter un adaptateur VMkernel `vmk1` sur `vSwitch1`.
2. Cocher le service **vMotion**.
3. Définir les adresses 192.168.2.11 (ESXi1) et 192.168.2.12 (ESXi2).

![Adaptateurs VMkernel d'ESXi1 : vmk1 porte vMotion en 192.168.2.11 (capture du 21/11/2026)](captures/vsphere/44-u-vmk1.jpg)

*Figure 44 : Adaptateurs VMkernel d'ESXi1 : vmk1 porte vMotion en 192.168.2.11 (capture du 21/11/2026)*

![Adaptateurs VMkernel d'ESXi2 : vmk1 porte vMotion en 192.168.2.12 (capture du 21/11/2026)](captures/vsphere/45-u-vmk2.jpg)

*Figure 45 : Adaptateurs VMkernel d'ESXi2 : vmk1 porte vMotion en 192.168.2.12 (capture du 21/11/2026)*

![Adaptateur vmk1 d'ESXi1 : le service vMotion est activé](captures/vsphere/46-vmk1.jpg)

*Figure 46 : Adaptateur vmk1 d'ESXi1 : le service vMotion est activé*

![Adaptateur vmk1 d'ESXi2 : adresse 192.168.2.12 sur vSwitch1](captures/vsphere/47-vmk2.jpg)

*Figure 47 : Adaptateur vmk1 d'ESXi2 : adresse 192.168.2.12 sur vSwitch1*

### 8.2 Première migration : ESXi1 vers ESXi2

Au premier essai, le contrôle de compatibilité a signalé deux blocages : une image ISO connectée au lecteur CD et l'absence de carte physique sur le réseau vMotion d'ESXi1.

![Les deux blocages détectés avant la migration](captures/vsphere/48-compat-ko.jpg)

*Figure 48 : Les deux blocages détectés avant la migration*

**Corrections :** le lecteur CD a été déconnecté et la carte `vmnic1` a été rattachée à `vSwitch1`.

![vmnic1 est rattachée à vSwitch1 sur ESXi1](captures/vsphere/49-uplink1.jpg)

*Figure 49 : vmnic1 est rattachée à vSwitch1 sur ESXi1*

![Première migration terminée à 13 h 47 : ESXi1 vers ESXi2](captures/vsphere/50-mig1-ok.jpg)

*Figure 50 : Première migration terminée à 13 h 47 : ESXi1 vers ESXi2*

### 8.3 Seconde migration : ESXi2 vers ESXi1

Cette seconde migration, en sens inverse, montre toutes les étapes de l'assistant.

![Avant la migration : la VM est sur l'hôte 192.168.1.122](captures/vsphere/51-m-before.jpg)

*Figure 51 : Avant la migration : la VM est sur l'hôte 192.168.1.122*

![Clic droit sur la VM, puis Migrer](captures/vsphere/52-m-menu.jpg)

*Figure 52 : Clic droit sur la VM, puis Migrer*

![Choix du calcul et du stockage](captures/vsphere/53-m-type.jpg)

*Figure 53 : Choix du calcul et du stockage*

![Choix de l'hôte de destination 192.168.1.121](captures/vsphere/54-m-host.jpg)

*Figure 54 : Choix de l'hôte de destination 192.168.1.121*

![Contrôle de compatibilité réussi](captures/vsphere/55-m-compat.jpg)

*Figure 55 : Contrôle de compatibilité réussi*

![Choix de la banque de données d'ESXi1](captures/vsphere/56-m-store.jpg)

*Figure 56 : Choix de la banque de données d'ESXi1*

![Choix du réseau VMs](captures/vsphere/57-m-net.jpg)

*Figure 57 : Choix du réseau VMs*

![vMotion planifié avec une priorité élevée](captures/vsphere/58-m-prio.jpg)

*Figure 58 : vMotion planifié avec une priorité élevée*

![Récapitulatif avant le lancement](captures/vsphere/59-m-ready.jpg)

*Figure 59 : Récapitulatif avant le lancement*

![Migration terminée à 14 h 18, après la correction décrite en partie 10](captures/vsphere/60-m-ok.jpg)

*Figure 60 : Migration terminée à 14 h 18, après la correction décrite en partie 10*

![Après la migration : la VM allumée fonctionne sur ESXi1](captures/vsphere/61-m-after.jpg)

*Figure 61 : Après la migration : la VM allumée fonctionne sur ESXi1*

> [!TIP]
> **Vérification :** La VM est restée sous tension pendant la migration et elle est passée d'ESXi2 à ESXi1.

## 9. vSphere HA : haute disponibilité

**vSphere HA** (High Availability) surveille les hôtes du cluster. Si l'un d'eux tombe en panne, HA redémarre ses machines virtuelles sur un autre hôte.

### 9.1 Configuration

1. Ouvrir **CLUSTER1 > Configurer > Disponibilité vSphere > Modifier** et activer vSphere HA.
2. Vérifier la réponse en cas de panne de l'hôte : **Redémarrer les machines virtuelles**.
3. Désactiver le **contrôle d'admission**.

![Surveillance des hôtes activée et redémarrage des VM en cas de panne](captures/vsphere/62-ha-cfg.jpg)

*Figure 62 : Surveillance des hôtes activée et redémarrage des VM en cas de panne*

![Contrôle d'admission désactivé](captures/vsphere/63-ha-adm.jpg)

*Figure 63 : Contrôle d'admission désactivé*

Le contrôle d'admission réserve des ressources pour absorber une panne. Il est désactivé car ESXi2 (8 Go) ne pourrait pas reprendre toute la charge d'ESXi1 (16 Go).

![vSphere HA est actif sur CLUSTER1](captures/vsphere/64-ha-ok.jpg)

*Figure 64 : vSphere HA est actif sur CLUSTER1*

### 9.2 Vérification

![L'agent HA a été configuré sur les deux hôtes](captures/vsphere/65-ha-task.jpg)

*Figure 65 : L'agent HA a été configuré sur les deux hôtes*

![ESXi1 est l'hôte principal, le second hôte lui est connecté, aucune erreur](captures/vsphere/66-ha-sum.jpg)

*Figure 66 : ESXi1 est l'hôte principal, le second hôte lui est connecté, aucune erreur*

> [!TIP]
> **Vérification :** Les agents HA communiquent : un hôte principal, un hôte secondaire connecté, zéro hôte en échec ou isolé.

### 9.3 Limite du test de panne

![Aucune banque de données partagée pour les signaux de pulsation](captures/vsphere/67-ha-beat.jpg)

*Figure 67 : Aucune banque de données partagée pour les signaux de pulsation*

> [!IMPORTANT]
> **Ce qui n'a pas été testé**
>
> Le redémarrage d'une VM après la panne d'un hôte **n'a pas été testé**. HA exige un **stockage partagé** (iSCSI, NFS ou vSAN) pour que l'hôte survivant accède aux disques de la VM. Ici, les banques de données sont locales. De plus, couper ESXi1 arrêterait aussi vCenter.

## 10. Incident rencontré et solution

Lors de la seconde migration, un premier essai a échoué à 14 h 11, alors que le contrôle de compatibilité était réussi.

### 10.1 Symptôme

![La migration reste bloquée à 22 %](captures/vsphere/68-m-run.jpg)

*Figure 68 : La migration reste bloquée à 22 %*

![Message d'erreur : 192.168.2.12 ne parvient pas à joindre 192.168.2.11](captures/vsphere/69-m-ko.jpg)

*Figure 69 : Message d'erreur : 192.168.2.12 ne parvient pas à joindre 192.168.2.11*

### 10.2 Analyse

Le réseau de gestion répondait normalement. Le problème venait donc du réseau vMotion. Les réseaux virtuels associés aux cartes avaient changé depuis la première migration : les cartes utilisées par `vSwitch1` n'étaient pas reliées au même réseau virtuel dans VMware Workstation :

| Hôte | Carte de vSwitch1 | Réseau VMware Workstation |
| --- | --- | --- |
| ESXi1 | vmnic1 | VMnet2 |
| ESXi2 | vmnic2 | VMnet3 |

![Avant correction : vSwitch1 d'ESXi2 utilisait vmnic2](captures/vsphere/70-inc-vs1.jpg)

*Figure 70 : Avant correction : vSwitch1 d'ESXi2 utilisait vmnic2*

![Avant correction : vmnic1 d'ESXi2 était rattachée à vSwitch0](captures/vsphere/71-inc-vs0.jpg)

*Figure 71 : Avant correction : vmnic1 d'ESXi2 était rattachée à vSwitch0*

### 10.3 Correction

1. Sur ESXi2, retirer `vmnic1` de `vSwitch0`.
2. Sur `vSwitch1`, remplacer `vmnic2` par `vmnic1`, reliée à VMnet2 comme sur ESXi1.
3. Relancer la migration. **Aucune adresse IP n'a été modifiée.**

![Remplacement de vmnic2 par vmnic1 sur vSwitch1](captures/vsphere/72-inc-fix.jpg)

*Figure 72 : Remplacement de vmnic2 par vmnic1 sur vSwitch1*

> [!TIP]
> **Vérification :** La migration suivante s'est terminée avec succès à 14 h 18 (figure [60](captures/vsphere/60-m-ok.jpg)).

### 10.4 Alarmes restantes

![Alarmes affichées sur le cluster après la correction](captures/vsphere/73-alarms.jpg)

*Figure 73 : Alarmes affichées sur le cluster après la correction*

Les alarmes « Perte de redondance de la liaison montante » sont normales : chaque commutateur n'a qu'une seule carte physique. En production, il en faudrait deux. L'alarme « Connectivité réseau perdue » est liée au remplacement de la carte. L'hôte répond de nouveau et la migration a réussi.

## 11. Bilan

### 11.1 Résultats des tests

| Test | Résultat observé | État |
| --- | --- | --- |
| NTP | Service démarré sur les deux hôtes | Réussi |
| Accès SSH | Le port 22 répond sur les deux hôtes | Réussi |
| Compte user1 | Rôle Administrateur sur les deux hôtes | Réussi |
| Connexion web avec user1 | Session ouverte sur les deux hôtes | Réussi |
| Cluster | Deux hôtes connectés | Réussi |
| DRS | Deux placements automatiques de la VM | Réussi |
| Pool de ressources | 1 500 MHz réservés, VM dans le pool | Réussi |
| Règle d'affinité | Active, 0 conflit | Réussi |
| vMotion ESXi1 vers ESXi2 | Terminée à 13 h 47 | Réussi |
| vMotion ESXi2 vers ESXi1 | Échec à 14 h 11, puis terminée à 14 h 18 | Réussi |
| vSphere HA | Un hôte principal et un secondaire | Réussi |
| Bascule HA après une panne | Impossible sans stockage partagé | Non testé |

![Tâches vCenter terminées : migrations et exécution de DRS](captures/vsphere/74-tasks.jpg)

*Figure 74 : Tâches vCenter terminées : migrations et exécution de DRS*

### 11.2 Conclusion

L'infrastructure est opérationnelle. Les deux ESXi sont administrés depuis vCenter, DRS place les machines virtuelles, vMotion les déplace à chaud et HA surveille les hôtes.

L'incident vMotion a montré l'importance du câblage réseau : un contrôle de compatibilité réussi ne garantit pas que les hôtes communiquent sur le réseau de migration.

Trois améliorations sont possibles :

- ajouter un stockage partagé pour tester une vraie bascule HA ;
- ajouter une seconde carte réseau à chaque commutateur virtuel ;
- attribuer une licence à vCenter avant le 20/01/2027.
