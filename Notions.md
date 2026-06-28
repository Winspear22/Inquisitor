# NOTIONS — Projet Inquisitor

> **Bienvenue, apprenti·e.** Ceci est ton grimoire de réseau. Chaque section prend le temps
> d'expliquer *pourquoi* les choses existent avant de dire *comment* elles marchent.
> Si une notion te bloque, respire : elle a bloqué tout le monde avant toi.
> Personne n'est né avec la RFC 826 gravée dans le crâne.

---

## 1. LE MODÈLE OSI — Pourquoi on en parle encore

Imagine que tu doives envoyer une lettre à quelqu'un. Tu n'as pas besoin de savoir
comment fonctionne le camion de La Poste, ni quel câble sous-marin transportera ton
email. Tu écris ton message, tu mets l'adresse, et ça part.

Le **modèle OSI** (Open Systems Interconnection), c'est exactement ça : une
décomposition en **7 couches** qui permet à chaque niveau de faire son travail
sans se soucier des autres. On ne va pas toutes les détailler ici, seulement
celles qui touchent au projet.

| Couche | Nom | Ce qu'elle transporte | Analogie postale |
|--------|-----|----------------------|------------------|
| 2 | Liaison (Ethernet) | **Trames** entre voisins immédiats | Le facteur qui connaît ton adresse physique |
| 2.5 | ARP | Résolution IP → MAC | L'annuaire du quartier |
| 3 | Réseau (IP) | **Paquets** de bout en bout | L'adresse postale (pays, ville, rue) |
| 4 | Transport (TCP) | **Segments** fiables et ordonnés | L'accusé de réception |
| 7 | Application (FTP) | Commandes et données | Le contenu de ta lettre |

> **Insight central** : Le réseau est une suite d'encapsulations — des poupées russes.
> Ethernet contient ARP ou IP, qui contient TCP, qui contient FTP. Pour espionner
> (ou attaquer), il faut déballer chaque couche dans le bon ordre.
> Comprendre ça, c'est comprendre 80% du projet.

---

## 2. ETHERNET — Le langage du câble

### 2.1 Pourquoi Ethernet existe

Quand deux machines sont branchées sur le même switch (ou le même câble coaxial,
à l'époque), elles ont besoin d'un protocole pour s'échanger des données **sans se
marcher dessus**. Ethernet est né dans les années 70 chez Xerox PARC — oui, le
même labo qui a inventé la souris et les fenêtres.

À l'origine, le medium était **partagé** : tout le monde entendait tout le monde.
Il fallait un moyen de dire « ce message est pour toi, pas pour les autres ».
D'où l'adresse MAC.

### 2.2 La trame Ethernet

Une **trame** (frame), c'est le bloc de données qui circule effectivement sur le
fil de cuivre ou la fibre. Elle a un format très rigide :

```
┌────────────┬────────────┬───────────┬─────────────────────┬──────┐
│  MAC dst   │  MAC src   │ EtherType │      Payload        │ FCS  │
│  6 octets  │  6 octets  │  2 octets │   46 à 1500 octets  │ 4 o  │
└────────────┴────────────┴───────────┴─────────────────────┴──────┘
```

- **MAC destination** (6 octets) : à qui la trame est adressée.
  `ff:ff:ff:ff:ff:ff` = tout le monde (broadcast).
- **MAC source** (6 octets) : qui envoie.
- **EtherType** (2 octets) : que contient le payload ?
  `0x0800` = IPv4, `0x0806` = ARP.
- **Payload** : les données utiles (un paquet IP, une requête ARP…).
  Minimum 46 octets ; si le vrai contenu est plus petit, on bourre avec du padding.
- **FCS** : Frame Check Sequence, une somme de contrôle (CRC32) pour détecter
  les erreurs de transmission. La carte réseau la vérifie automatiquement.

> **Insight** : Une adresse MAC, c'est 6 octets (48 bits). Les 3 premiers
> identifient le constructeur — l'OUI (Organizationally Unique Identifier).
> Les 3 derniers sont un numéro de série. C'est pour ça que tu peux savoir
> qu'une carte réseau vient d'Intel ou de Realtek rien qu'en regardant les
> 6 premiers chiffres hexa. La trame max fait 1518 octets : 14 d'en-tête
> + 1500 de payload (le MTU) + 4 de FCS.

### 2.3 Pourquoi c'est important dans Inquisitor

Quand tu fais de l'ARP spoofing, tu **forges des trames Ethernet** avec ta
propre MAC source mais en prétendant que l'IP source est celle de la gateway.
Tu prends l'identité de quelqu'un d'autre au niveau 2. Sans comprendre la trame,
tu ne peux pas la falsifier.

---

## 3. ARP — L'annuaire du réseau local

### 3.1 Le problème qu'ARP résout

Quand ta machine veut envoyer un paquet à `192.168.1.1`, elle a besoin de savoir
**quelle adresse MAC** correspond à cette IP. Sans ça, elle ne peut même pas
construire la trame Ethernet (il faut remplir le champ « MAC destination »).

C'est comme si tu connaissais le nom de quelqu'un mais pas son adresse postale :
impossible d'envoyer une lettre.

**ARP (Address Resolution Protocol)** est la solution : un protocole minimaliste
qui demande « Qui a l'IP X ? » et obtient en réponse « C'est moi, ma MAC est Y ».

ARP est défini dans la **RFC 826** (1982). Il se situe entre la couche 2 et la
couche 3 — on dit parfois « couche 2.5 ».

### 3.2 Le cache ARP : une mémoire temporaire

Ta machine ne fait pas une requête ARP à chaque paquet envoyé. Elle garde les
associations IP→MAC dans un **cache ARP**, une petite table en mémoire.
Chaque entrée a une durée de vie (**TTL**, 30 à 60 secondes en général) et
expire pour éviter de garder des associations obsolètes.

Affiche le cache avec :
```bash
arp -a
ip neigh show
```

C'est **ce cache qu'on va empoisonner**. Si on y écrit une fausse association,
la victime enverra ses paquets à la mauvaise personne.

### 3.3 Le fonctionnement normal

Voici le dialogue complet :

```
Alice (192.168.1.42, MAC aa:aa:aa) veut joindre 192.168.1.1

1. Alice crie sur le réseau (broadcast) :
   "QUI A 192.168.1.1 ? DITES-LE À aa:aa:aa"
   → ARP Request : oper=1, sha=aa:aa:aa, spa=192.168.1.42,
                   tha=00:00:00:00:00:00, tpa=192.168.1.1

2. Bob (192.168.1.1, MAC bb:bb:bb) répond directement à Alice :
   "192.168.1.1 EST EN bb:bb:bb"
   → ARP Reply : oper=2, sha=bb:bb:bb, spa=192.168.1.1,
                 tha=aa:aa:aa, tpa=192.168.1.42

3. Alice stocke l'association (192.168.1.1 → bb:bb:bb) dans son cache ARP.
```

Quelques points clés :
- La **request** est envoyée en **broadcast** (MAC destination = `ff:ff:ff:ff:ff:ff`). Tout le monde la reçoit.
- La **reply** est envoyée en **unicast** (MAC destination = celle qui a demandé). Mais rien n'empêche de l'envoyer à quelqu'un d'autre...
- Le champ `tha` (Target Hardware Address) vaut `00:00:00:00:00:00` dans une request puisque c'est justement ce qu'on cherche.

### 3.4 La faille : pourquoi l'ARP spoofing marche

Le protocole ARP a été conçu en **1982**, à une époque où l'on faisait confiance
à tout le monde sur le réseau. **Il n'y a aucune authentification.**

N'importe qui peut envoyer une reply à n'importe quel moment, et la machine qui
la reçoit met à jour son cache **sans vérifier si elle avait posé une question**.
C'est le mode « gratuitous ARP », utilisé légitimement pour annoncer son arrivée
sur le réseau (et détecter les conflits d'IP), mais détournable.

> **Insight** : C'est comme si quelqu'un pouvait glisser une fausse page dans
> ton carnet d'adresses à tout moment, et que tu la croyais sans vérifier.

### 3.5 L'attaque concrète

```
L'attaquant (MAC cc:cc:cc) envoie en boucle :

→ À la VICTIME (192.168.1.42) :
   ARP Reply forgée : "192.168.1.1 est en cc:cc:cc"
   (spa=IP_gateway, sha=MAC_attaquant)
   → La victime croit que l'attaquant est la gateway.

→ À la GATEWAY (192.168.1.1) :
   ARP Reply forgée : "192.168.1.42 est en cc:cc:cc"
   (spa=IP_victime, sha=MAC_attaquant)
   → La gateway croit que l'attaquant est la victime.
```

Résultat :

```
Avant :  Victime ──→ Gateway ──→ Internet

Après :  Victime ──→ ATTAQUANT ──→ Gateway ──→ Internet
                         │
                    Tout passe par moi.
                    Je peux lire, modifier, bloquer.
```

C'est le **Man-in-the-Middle (MITM)** en **full-duplex**. Le « full-duplex »
signifie que tu empoisonnes les deux sens, pas juste un. Si tu n'empoisonnes
que la victime, tu vois ce qu'elle envoie mais pas les réponses. Avec le
full-duplex, tu vois toute la conversation.

### 3.6 La structure du paquet ARP en détail

```
 0                   1                   2                   3
 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
┌─────────────────┬─────────────────┬───────────────┬───────────────┐
│     htype       │     ptype       │     hlen      │     plen      │
│   (2 octets)    │   (2 octets)    │   (1 octet)   │   (1 octet)   │
├─────────────────┴─────────────────┴───────────────┴───────────────┤
│     oper (2 octets) : 1=Request, 2=Reply                          │
├───────────────────────────────────────────────────────────────────┤
│     sha (6 octets) — Sender Hardware Address (MAC source)         │
├───────────────────────────────────────────────────────────────────┤
│     spa (4 octets) — Sender Protocol Address (IP source)          │
├───────────────────────────────────────────────────────────────────┤
│     tha (6 octets) — Target Hardware Address (MAC cible)          │
├───────────────────────────────────────────────────────────────────┤
│     tpa (4 octets) — Target Protocol Address (IP cible)           │
└───────────────────────────────────────────────────────────────────┘
                 Total : 28 octets (pour ARP seul)
                 Avec Ethernet : 14 + 28 = 42 octets
```

- **htype** = 1 → Ethernet (le seul type de matériel qu'on verra).
- **ptype** = 0x0800 → IPv4 (le protocole qu'on résout).
- **hlen** = 6 → une adresse MAC fait 6 octets.
- **plen** = 4 → une adresse IPv4 fait 4 octets.
- **oper** = 1 → Request (« Qui a cette IP ? »).
- **oper** = 2 → Reply (« Cette IP est à cette MAC »).
- **tha** = `00:00:00:00:00:00` dans une request (on ne sait pas encore).
- **spa** = l'IP de celui qui envoie.
- **tpa** = l'IP qu'on cherche (request) ou qu'on revendique (reply).

> **Piège classique** : Dans une reply forgée, `spa` et `sha` sont les valeurs
> que tu veux faire croire à la victime. Tu mets `spa=IP_gateway` et `sha=TA_MAC`.
> La victime associera l'IP de la gateway à TA MAC. C'est tout l'art du spoofing.

### 3.7 Pourquoi il faut envoyer en continu

Les caches ARP ont un **TTL** (Time To Live) de 30 à 60 secondes. Si tu arrêtes
d'envoyer tes fausses replies, la victime finira par refaire une vraie requête
ARP, recevra la vraie réponse, et ton spoofing sera cassé.

Il faut donc **maintenir la pression** en envoyant des replies forgées toutes
les 1 à 2 secondes. C'est pour ça que ton programme a une boucle d'empoisonnement
qui tourne en permanence dans un thread séparé.

---

## 4. IPv4 — L'adressage universel

### 4.1 Pourquoi IP ?

Ethernet permet de parler à ses voisins immédiats (même réseau local). Mais
comment atteindre une machine à l'autre bout du monde ? Il faut un système
d'adressage **hiérarchique**, qui permette de router les paquets de proche
en proche sans que chaque routeur connaisse toutes les machines de la planète.

IPv4 utilise des adresses de **32 bits** (4 octets), écrites en notation
décimale pointée : `192.168.1.1`, où chaque nombre représente un octet (0–255).

Exemple : `192.168.1.1` = `0xC0 0xA8 0x01 0x01` = `0xC0A80101` (en hex).

### 4.2 L'en-tête IPv4 minimal (20 octets)

```
 0                   1                   2                   3
 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
┌───────┬───────┬─────────────────────────────────────────────────┐
│ Ver=4 │  IHL  │     DSCP/ECN    │         Total Length          │
├───────────────────────────────┬─────────────────────────────────┤
│         Identification        │ Flags │     Fragment Offset     │
├───────────────────────────────┼───────┼─────────────────────────┤
│    TTL        │ Protocol (6)  │        Header Checksum          │
├───────────────────────────────┴─────────────────────────────────┤
│                      Source IP Address                          │
├─────────────────────────────────────────────────────────────────┤
│                   Destination IP Address                        │
└─────────────────────────────────────────────────────────────────┘
```

Les champs qui nous intéressent dans Inquisitor :
- **Version (4 bits)** : `4` pour IPv4.
- **IHL (4 bits)** : Internet Header Length, en mots de 32 bits.
  `5` = 20 octets (minimum, et le plus courant). IHL × 4 = taille en octets.
- **Total Length (16 bits)** : taille du datagramme entier (en-tête + données).
- **Protocol (8 bits)** : `0x06` = TCP, `0x01` = ICMP.
  C'est ce champ qui indique ce qui suit l'en-tête IP.
- **Source IP (32 bits)** : qui envoie.
- **Destination IP (32 bits)** : qui reçoit.
- **TTL (8 bits)** : Time To Live, décrémenté à chaque routeur. Empêche les
  paquets de tourner en boucle indéfiniment.

> **Insight pour le parsing** : Pour traverser l'en-tête IP, tu lis les 4 bits
> de poids faible du premier octet (IHL), tu multiplies par 4, et tu sautes ce
> nombre d'octets. Tu es maintenant au début de la couche suivante (TCP, ICMP…).

---

## 5. TCP — La fiabilité au-dessus du chaos

### 5.1 Le problème qu'IP ne résout pas

IP fait du **best effort** : il envoie les paquets et espère que ça arrive.
Pas de garantie d'ordre, pas de garantie de livraison, pas de contrôle de flux.
Si un paquet se perd en chemin, tant pis.

Pour des applications comme le transfert de fichiers (FTP), le web, ou l'email,
c'est inacceptable. On a besoin de :
- Garantir que **toutes** les données arrivent, sans perte.
- Les remettre **dans l'ordre** d'émission.
- Ne pas **saturer** le destinataire (contrôle de flux).
- Pouvoir **multiplexer** plusieurs conversations simultanées sur une même
  machine (grâce aux ports).

**TCP (Transmission Control Protocol)** fait tout ça. C'est la couche 4.

### 5.2 L'en-tête TCP minimal (20 octets)

```
 0                   1                   2                   3
 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
┌─────────────────────────────────────────────────────────────────┐
│          Source Port            │        Destination Port       │
├─────────────────────────────────────────────────────────────────┤
│                        Sequence Number                          │
├─────────────────────────────────────────────────────────────────┤
│                     Acknowledgment Number                       │
├───────┬───────────┬─────────────────────────────────────────────┤
│ Data  │  Reserved │  Flags (SYN, ACK, FIN, RST, PSH, URG, ...) │
│ Offset│           │                                             │
├───────┴───────────┼─────────────────────────────────────────────┤
│    Window Size     │                                             │
├───────────────────┼─────────────────────────────────────────────┤
│     Checksum      │          Urgent Pointer                     │
├───────────────────┴─────────────────────────────────────────────┤
│              Options (padding) — si Data Offset > 5             │
└─────────────────────────────────────────────────────────────────┘
```

- **Port source / destination** (16 bits chacun) : identifient l'application.
  Port 21 = FTP control, port 20 = FTP data. Voir `/etc/services` pour la liste.
- **Sequence Number** (32 bits) : position du premier octet de ce segment dans
  le flux. TCP numérote chaque octet envoyé.
- **ACK Number** (32 bits) : le prochain octet attendu. « J'ai reçu jusqu'au
  N-1, envoie-moi l'octet N. »
- **Data Offset** (4 bits de poids fort du 12ᵉ octet) : taille de l'en-tête
  en mots de 32 bits. Minimum = 5 (20 octets).
- **Flags** : SYN (ouverture de connexion), ACK (acquittement), FIN (fermeture),
  RST (reset brutal), PSH (pousse les données vers l'application).
- **Window Size** : combien d'octets le récepteur est prêt à recevoir
  (contrôle de flux).

> **Insight pour le parsing** : Tout comme IP, tu lis le Data Offset (4 bits),
> tu multiplies par 4, tu sautes. Ensuite tu es dans le payload TCP.
> Dans Inquisitor, ce payload contient les commandes FTP en clair.

### 5.3 Le three-way handshake

Avant d'échanger des données, TCP établit la connexion en 3 étapes.
C'est le **three-way handshake** :

```
Client                                  Serveur
  │                                       │
  │── SYN, seq=x ──────────────────────→ │  (1) "Je veux parler, mon numéro de départ est x"
  │                                       │
  │←── SYN+ACK, seq=y, ack=x+1 ──────── │  (2) "OK, mon numéro est y, j'attends ton octet x+1"
  │                                       │
  │── ACK, ack=y+1 ────────────────────→ │  (3) "Bien reçu, j'attends ton octet y+1"
  │                                       │
  │═══════ CONNEXION ÉTABLIE ═══════════│
```

> **Pourquoi 3 étapes et pas 2 ?** Parce que le réseau peut dupliquer ou
> retarder des vieux paquets. Le 3-way handshake garantit que les deux côtés
> sont vivants et synchronisés sur les numéros de séquence.

### 5.4 Pourquoi les segments TCP peuvent arriver fragmentés

TCP est un **flux** (stream), pas une suite de messages. Il garantit l'ordre
et l'intégrité, mais pas les frontières. Une commande FTP `USER toto\r\n`
peut arriver en deux morceaux : `US` puis `ER toto\r\n`.

Quand tu sniffes, tu dois **accumuler les octets** jusqu'à rencontrer `\r\n`
(CRLF, la fin de ligne FTP). C'est un piège classique du parsing réseau.

---

## 6. FTP — Le dinosaure qu'on espionne

### 6.1 Pourquoi FTP existe encore

FTP (File Transfer Protocol) date de **1985** (RFC 959). C'est l'un des plus
vieux protocoles applicatifs encore en usage. Il a été conçu pour transférer
des fichiers entre machines, à une époque où la sécurité n'était pas une
préoccupation — les réseaux étaient fermés, on se faisait confiance.

**Sa particularité** : FTP utilise **deux connexions TCP séparées**.
C'est rare et c'est ce qui le rend à la fois puissant et difficile à sécuriser.

### 6.2 Les deux canaux

| Canal | Port typique | Rôle |
|-------|-------------|------|
| **Control** | 21 (serveur) | Commandes (`USER`, `PASS`, `STOR`, `RETR`…) et réponses (`220`, `331`, `230`…) |
| **Data** | 20 ou aléatoire | Transfert effectif du fichier ou du listing |

Pourquoi deux canaux ? Imagine que tu transfères un fichier de 2 Go. Si la
commande et les données passaient par le même canal, tu serais bloqué pendant
tout le transfert, incapable d'envoyer une commande d'annulation ou de changer
de répertoire. Séparer la commande du transfert permet de garder le canal de
contrôle réactif à tout moment.

> **Insight** : C'est exactement ce double canal qui rend FTP difficile à
> firewalleter (le pare-feu doit ouvrir dynamiquement le port data) et a
> précipité son remplacement par SFTP/SCP. Mais pour l'attaquant, c'est
> parfait : le canal de commande est **en clair**, non chiffré. Tout ce
> qu'on intercepte est lisible. Login, mot de passe, noms de fichiers : tout.

### 6.3 Le mode actif (PORT) — expliqué simplement

En mode actif, c'est le **client** qui ouvre un port et attend que le
**serveur** se connecte à lui pour le transfert de données. Le client
annonce son adresse et son port avec la commande `PORT`.

```
Client                                                Serveur
  │                                                     │
  │── PORT 192,168,1,42,7,194 ────────────────────────→│
  │   "J'écoute sur 192.168.1.42 port 7*256+194=1986"  │
  │                                                     │
  │←── 200 PORT command successful ────────────────────│
  │                                                     │
  │── LIST ────────────────────────────────────────────→│
  │                                                     │
  │←── 150 Opening data connection ────────────────────│
  │                                                     │
  │←══ LE SERVEUR SE CONNECTE AU CLIENT port 1986 ════│  (canal data)
  │←══ envoie le listing, puis ferme la connexion ════│
  │                                                     │
  │←── 226 Transfer complete ──────────────────────────│
```

La notation `a,b,c,d,p1,p2` encode :
- IP = `a.b.c.d`
- Port = `p1 × 256 + p2`

Exemple : `192,168,1,42,7,194` → IP `192.168.1.42`, port `7×256+194 = 1986`.

> **Pourquoi cette notation bizarre ?** Parce que FTP est un protocole texte,
> et qu'il fallait transmettre des valeurs binaires (l'IP et le port) avec
> des caractères imprimables, sur 7 bits (ASCII). D'où cette décomposition
> en nombres décimaux séparés par des virgules.

### 6.4 Les commandes FTP qui comptent pour l'espionnage

| Commande | Syntaxe | Ce qu'elle fait | Intérêt pour l'attaquant |
|----------|---------|-----------------|--------------------------|
| `USER` | `USER toto` | Envoie le nom d'utilisateur | On capture l'identifiant |
| `PASS` | `PASS secret` | Envoie le mot de passe **en clair** | **Cible n°1** |
| `STOR` | `STOR fichier` | Upload un fichier vers le serveur | On peut voler le contenu uploadé |
| `RETR` | `RETR fichier` | Télécharge un fichier depuis le serveur | On peut voler le contenu téléchargé |
| `LIST` | `LIST` | Liste les fichiers (passe par le canal data) | On espionne l'arborescence |
| `NLST` | `NLST` | Comme LIST mais noms seuls (plus simple) | Plus facile à parser |
| `PORT` | `PORT a,b,c,d,p1,p2` | Déclare le mode actif | On voit l'IP du client |
| `PASV` | `PASV` | Passe en mode passif | Le serveur donne le port data |
| `QUIT` | `QUIT` | Déconnexion propre | Fin de session |
| `CWD` | `CWD dossier` | Change de répertoire | On suit la navigation |
| `PWD` | `PWD` | Affiche le répertoire courant | On sait où on est |

### 6.5 Les codes de réponse — le langage du serveur

Chaque réponse FTP commence par un code à 3 chiffres. Le premier chiffre
donne le statut, le deuxième la catégorie, le troisième est spécifique.

| Code | Signification | Traduction humaine |
|------|--------------|-------------------|
| `220` | Service ready | « Bonjour, qui es-tu ? » |
| `331` | User OK, need password | « L'utilisateur existe, donne le mot de passe » |
| `230` | User logged in | « Connecté, bienvenue ! » |
| `150` | Opening data connection | « Je prépare le transfert de fichier » |
| `226` | Transfer complete | « Transfert terminé, canal data fermé » |
| `221` | Goodbye | « Au revoir, déconnexion » |
| `530` | Not logged in | « Mauvais login ou mot de passe » |
| `200` | Command okay | « Commande acceptée » |

> **Insight mnémotechnique** : le 2ᵉ chiffre indique la catégorie :
> `x0x` = syntaxe, `x1x` = information, `x2x` = connexion,
> `x3x` = authentification, `x5x` = système de fichiers.
> Pas besoin d'apprendre tous les codes, juste de reconnaître les motifs.

---

## 7. LIBPCAP — L'art d'écouter sans être vu

### 7.1 Qu'est-ce que libpcap ?

**libpcap** (Packet Capture Library) est la bibliothèque standard pour capturer
des paquets réseau. C'est le moteur derrière `tcpdump` et Wireshark. Elle permet de :
- Mettre une interface en mode **promiscuous** (écouter tout le trafic qui passe,
  pas seulement ce qui est destiné à ta propre MAC).
- Appliquer des **filtres BPF** pour ne garder que les paquets qui t'intéressent.
- Recevoir chaque paquet via un **callback** (fonction appelée pour chaque paquet).

### 7.2 Mode promiscuous : la clé de l'espionnage

Normalement, une carte réseau ignore les trames qui ne sont pas destinées à sa
MAC (sauf les broadcasts). En mode **promiscuous**, elle accepte TOUT.

Dans Inquisitor, c'est indispensable : en tant qu'attaquant MITM, tu reçois du
trafic destiné à la victime et à la gateway. Sans mode promiscuous, ta carte
rejetterait ces trames avant même que libpcap ne les voie.

### 7.3 Le flux de capture typique

```cpp
// 1. Trouver une interface
char errbuf[PCAP_ERRBUF_SIZE];
pcap_if_t *alldevs;
pcap_findalldevs(&alldevs, errbuf);
const char *device = alldevs->name;  // "eth0", "enp0s3"...

// 2. Ouvrir la capture
pcap_t *handle = pcap_open_live(
    device,   // nom de l'interface
    BUFSIZ,   // taille max capturée (65536 = tout)
    1,        // mode promiscuous (1 = oui !)
    1000,     // timeout en millisecondes
    errbuf    // buffer d'erreur
);

// 3. Compiler un filtre BPF
struct bpf_program fp;
pcap_compile(handle, &fp, "arp or (tcp port 21)", 0, PCAP_NETMASK_UNKNOWN);
pcap_setfilter(handle, &fp);

// 4. Lancer la boucle de capture
pcap_loop(handle, -1, packet_handler, reinterpret_cast<u_char*>(this));
//                   │   │              └─ pointeur vers tes données
//                   │   └─ callback appelé pour chaque paquet
//                   └─ -1 = boucle infinie

// 5. Pour arrêter proprement (depuis un autre thread)
pcap_breakloop(handle);

// 6. Nettoyer
pcap_freecode(&fp);
pcap_close(handle);
```

### 7.4 Le callback — ton point d'entrée sur chaque paquet

```cpp
void packet_handler(
    u_char *user,                    // les données que tu as passées à pcap_loop
    const struct pcap_pkthdr *header, // métadonnées : timestamp, tailles
    const u_char *packet              // les octets bruts de la trame Ethernet
) {
    // packet + 0  → début Ethernet (MAC dst)
    // packet + 6  → MAC src
    // packet + 12 → EtherType
    // packet + 14 → début IP ou ARP

    uint16_t ethertype = (packet[12] << 8) | packet[13];
    if (ethertype == 0x0806) {
        // C'est de l'ARP → parser 28 octets après Ethernet
    } else if (ethertype == 0x0800) {
        // C'est de l'IP → parser l'en-tête IP, puis TCP, puis FTP
    }
}
```

### 7.5 Filtres BPF — parle la langue des paquets

Le **Berkeley Packet Filter** est un petit langage de filtrage qui est compilé
en bytecode et exécuté **dans le noyau**. Ça évite de faire remonter des millions
de paquets inutiles en espace utilisateur. Le filtrage est extrêmement rapide.

| Filtre BPF | Capture |
|-----------|---------|
| `arp` | Uniquement les paquets ARP |
| `tcp port 21` | Uniquement FTP control |
| `arp or (tcp port 21)` | Les deux (notre filtre type) |
| `host 192.168.1.1` | Tout le trafic d'une IP spécifique |
| `src host 192.168.1.42 and tcp` | TCP émis par cette IP |
| `tcp[tcpflags] & (tcp-syn|tcp-fin) != 0` | Paquets avec SYN ou FIN |

> **Insight** : Un bon filtre BPF fait la différence entre un programme qui
> tourne à 0.1% de CPU et un qui sature un cœur. Ne sous-estime jamais la
> puissance d'un filtre bien choisi. Dans Inquisitor, `arp or (tcp port 21)`
> est le filtre parfait : tu vois l'empoisonnement ET les identifiants.

---

## 8. RAW SOCKETS — Émettre des paquets forgés

### 8.1 Pourquoi des raw sockets ?

Les sockets TCP/UDP classiques (`SOCK_STREAM`, `SOCK_DGRAM`) ne te laissent
pas contrôler les en-têtes — le kernel les construit pour toi. Pour forger des
trames ARP, tu dois descendre au **niveau 2** (liaison) et construire chaque
octet toi-même.

Les **raw sockets `AF_PACKET`** te donnent ce pouvoir. Tu écris les octets,
le kernel les envoie tels quels sur le câble.

**Attention** : créer un socket raw nécessite les privilèges root ou la
capabilité `CAP_NET_RAW`. Dans Docker, il faut l'option `--cap-add=NET_RAW`
ou le mode `--privileged`.

### 8.2 Création et envoi — la recette complète

```cpp
#include <sys/socket.h>
#include <linux/if_packet.h>  // struct sockaddr_ll
#include <net/if.h>           // struct ifreq, SIOCGIFINDEX
#include <arpa/inet.h>        // htons, htonl
#include <unistd.h>           // close
#include <cstring>            // memcpy

// Étape 1 : Créer le socket
int sock = socket(AF_PACKET, SOCK_RAW, htons(ETH_P_ARP));
//               │           │          └─ on ne veut que de l'ARP
//               │           └─ raw = on construit tout nous-mêmes
//               └─ domaine = niveau liaison (Ethernet)

if (sock < 0) {
    // Probablement pas assez de droits → CAP_NET_RAW manquant
    perror("socket");
    return;
}

// Étape 2 : Récupérer l'index de l'interface réseau
struct ifreq ifr = {};
strncpy(ifr.ifr_name, "eth0", IFNAMSIZ - 1);
ioctl(sock, SIOCGIFINDEX, &ifr);
int ifindex = ifr.ifr_ifindex;  // index de eth0

// Étape 3 : Récupérer la MAC de l'interface (utile pour le restore)
ioctl(sock, SIOCGIFHWADDR, &ifr);
uint8_t my_mac[6];
memcpy(my_mac, ifr.ifr_hwaddr.sa_data, 6);

// Étape 4 : Construire l'adresse de destination
struct sockaddr_ll addr = {};
addr.sll_family   = AF_PACKET;
addr.sll_protocol = htons(ETH_P_ARP);
addr.sll_ifindex  = ifindex;
addr.sll_halen    = 6;  // longueur d'une adresse MAC
memcpy(addr.sll_addr, mac_dest, 6);  // broadcast ou MAC spécifique

// Étape 5 : Envoyer
// buffer contient : [Ethernet 14 octets][ARP 28 octets] = 42 octets
ssize_t sent = sendto(sock, buffer, 42, 0,
                      (struct sockaddr*)&addr, sizeof(addr));

close(sock);
```

### 8.3 Pourquoi `htons()` et `htonl()` sont partout

Les réseaux utilisent le **big-endian** (network byte order = poids fort d'abord).
Les processeurs x86 utilisent le **little-endian** (poids faible d'abord).

Si tu écris la valeur `0x0800` (EtherType IPv4) sur x86, les octets en mémoire
sont `[0x00, 0x08]`. Sur le réseau, on attend `[0x08, 0x00]`.

| Fonction | Signification | Quand l'utiliser |
|----------|--------------|------------------|
| `htons(x)` | Host TO Network Short (16 bits) | Ports, EtherType, htype, ptype, oper |
| `ntohs(x)` | Network TO Host Short | Lecture de champs 16 bits reçus |
| `htonl(x)` | Host TO Network Long (32 bits) | Adresses IP |
| `ntohl(x)` | Network TO Host Long | Lecture d'une IP reçue |

> **Insight** : Ces fonctions sont des macros qui, sur x86, inversent les octets.
> Sur un processeur big-endian (certains ARM, SPARC), elles ne font rien.
> C'est pour ça qu'il faut **toujours** les utiliser : ton code devient portable
> sans que tu aies à réfléchir à l'architecture.

---

## 9. SIGNAUX — Arrêter proprement la machine

### 9.1 Le problème

Ton programme tourne dans une `pcap_loop` infinie. L'utilisateur appuie sur
`CTRL+C`. Que se passe-t-il ?

- Le kernel envoie `SIGINT` à ton processus.
- Si tu n'as pas de handler, le processus meurt immédiatement, **sans
  désempoisonner le réseau**.
- Les victimes gardent TA MAC dans leur table ARP et **perdent leur connexion**
  quand ton programme s'arrête.

C'est le cauchemar du pentester : laisser une trace, casser le réseau de la
cible, déclencher une enquête.

### 9.2 La solution propre

```cpp
#include <csignal>
#include <atomic>

// Variable globale atomique (lock-free, safe dans un handler de signal)
std::atomic<bool> g_running{true};

void signal_handler(int sig) {
    (void) sig;
    g_running.store(false);  // safe : lock-free, pas d'allocation
    // ⚠️ RIEN D'AUTRE ICI. Pas de cout, pas de malloc, pas de lock.
    //    Le handler de signal est un environnement ultra-restreint.
    //    Tout appel à une fonction non « async-signal-safe » est interdit.
}
```

Côté thread principal :

```cpp
std::signal(SIGINT, signal_handler);   // CTRL+C
std::signal(SIGTERM, signal_handler);  // kill

// Boucle d'empoisonnement (dans un thread séparé)
while (g_running.load()) {
    send_arp_reply_forged();
    std::this_thread::sleep_for(std::chrono::seconds(1));
}

// ICI : g_running est false, on fait le ménage
restore_arp();              // renvoyer les vraies MAC
pcap_breakloop(handle_);    // interrompre pcap_loop
// join les threads, close les sockets, etc.
```

### 9.3 Tableau des signaux courants

| Signal | Déclenché par | Peut-on le bloquer ? | Usage typique |
|--------|--------------|---------------------|---------------|
| `SIGINT` | CTRL+C | Oui | Arrêt propre |
| `SIGTERM` | `kill <PID>` | Oui | Arrêt propre (défaut) |
| `SIGKILL` | `kill -9 <PID>` | **Non** | Imparable, dernier recours |
| `SIGSEGV` | Segmentation fault | Oui (mais évite) | Crash → cleanup d'urgence |
| `SIGPIPE` | Écriture dans un pipe fermé | Oui | Ignorer ou gérer |

> **Règle d'or** : Le signal handler doit être le plus petit possible.
> Un flag atomique, c'est tout. Le vrai travail (restore, nettoyage) se fait
> dans le thread principal, après avoir détecté le changement du flag.

---

## 10. ARP SPOOFING — La théorie de l'attaque complète

### 10.1 Vue d'ensemble

```
                     ┌──────────────┐
                     │   Attaquant  │
                     │  (MITM actif)│
                     └──┬────────┬──┘
              ARP reply│        │ ARP reply
          "GW=moi"    │        │ "Victime=moi"
              ┌───────┘        └───────┐
              ▼                        ▼
     ┌────────────┐            ┌────────────┐
     │  Victime   │            │  Gateway   │
     │  .42      │◄──────────►│  .1        │
     └────────────┘  trafic    └────────────┘
                     légitime
                     DÉSORMAIS
                     INTERCEPTÉ
```

### 10.2 Les trois phases de l'attaque

**Phase 1 — Empoisonnement (thread ARP) :**
Tu envoies des ARP reply forgées, 2 à 5 fois par seconde, aux deux cibles.
La cadence est importante : les caches ARP expirent en ~30-60 secondes. Si tu
arrêtes d'envoyer, les vraies MAC peuvent revenir. Il faut **maintenir la pression**.

**Phase 2 — Interception (thread sniffing) :**
Pendant que l'empoisonnement tourne, libpcap sniffe le trafic. Tu filtres sur
`arp or (tcp port 21)` pour voir à la fois les ARP (debug) et les commandes
FTP (cible métier). Tu extrais les logins, mots de passe, noms de fichiers.

**Phase 3 — Restauration (au signal ou à la fin) :**
Quand le programme s'arrête, tu renvoies les **vraies** associations ARP aux
deux victimes pour nettoyer leur cache. Sans cette phase, les victimes gardent
ta MAC comme destination et ne peuvent plus communiquer.

> **Insight** : Le restore est un geste **éthique** ET **pratique**. Éthique
> parce que tu ne casses pas le réseau de la cible. Pratique parce qu'une
> victime qui perd sa connexion va enquêter, et risque de découvrir l'attaque.
> Un bon pentester ne laisse pas de traces.

### 10.3 Ce qui peut mal tourner

| Symptôme | Cause probable | Solution |
|----------|---------------|----------|
| `socket()` retourne -1 | Pas de `CAP_NET_RAW` ou `--privileged` dans Docker | Ajouter `--cap-add=NET_RAW` |
| `pcap_open_live` échoue | Interface inexistante ou permissions | Vérifier le nom d'interface (`ip link show`) |
| Les paquets ARP ne partent pas | `ifr.ifr_ifindex` invalide, `sockaddr_ll` mal rempli | Débugger en affichant les structures |
| `pcap_loop` ne voit rien | Filtre BPF trop restrictif ou pas en mode promiscuous | Tester sans filtre, vérifier le mode promiscuous |
| Le restore ARP ne fonctionne pas | Pas assez de paquets envoyés, ou MAC légitimes mal stockées | Envoyer 5-10 replies, stocker les vraies MAC avant l'attaque |
| Crash dans le signal handler | Handler trop complexe (cout, malloc, lock…) | Réduire à `atomic<bool> = false` uniquement |
| Commandes FTP coupées en deux | Buffer TCP fragmenté | Accumuler jusqu'à rencontrer `\r\n` |

---

## 11. PARSER DES PAQUETS — Le dépouillement chirurgical

### 11.1 La poupée russe — ordre de désencapsulation

```
Reçu sur le réseau : [Ethernet 14][IP 20][TCP 20+][Payload FTP ...]

1. Lire Ethernet[12:14] → EtherType (2 octets)
   - 0x0806 → c'est de l'ARP → parser la structure ARP (28 octets)
   - 0x0800 → c'est de l'IP → continuer

2. Lire IP[0] & 0x0F → IHL (4 bits de poids faible)
   ihl * 4 = taille de l'en-tête IP (presque toujours 20)

3. Lire IP[9] → Protocol
   - 0x06 → TCP → continuer
   - 0x01 → ICMP → ignorer (pas notre cible)

4. Skip IP header → arriver au début de TCP
   Lire TCP[12] >> 4 → Data Offset (4 bits de poids fort)
   data_offset * 4 = taille de l'en-tête TCP

5. Skip TCP header → arriver au début du payload FTP

6. Accumuler les octets du payload jusqu'à trouver "\r\n"
   → une commande ou réponse FTP complète
```

### 11.2 Conversion d'adresses — les outils C/C++

```cpp
// IP string → uint32_t binaire
uint32_t ip_bin;
inet_pton(AF_INET, "192.168.1.1", &ip_bin);
// ip_bin vaut 0xC0A80101 (en big-endian, donc en mémoire : 01 01 A8 C0)

// uint32_t → IP string
char buf[INET_ADDRSTRLEN];  // 16 caractères, défini dans <arpa/inet.h>
inet_ntop(AF_INET, &ip_bin, buf, INET_ADDRSTRLEN);
// buf = "192.168.1.1"

// MAC string → uint8_t[6]
uint8_t mac[6];
std::istringstream iss("aa:bb:cc:dd:ee:ff");
std::string byte_str;
int i = 0;
while (std::getline(iss, byte_str, ':') && i < 6) {
    mac[i++] = static_cast<uint8_t>(std::stoi(byte_str, nullptr, 16));
}

// uint8_t[6] → MAC string
char mac_str[18];  // 17 caractères + null terminator
snprintf(mac_str, sizeof(mac_str), "%02x:%02x:%02x:%02x:%02x:%02x",
         mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);
```

### 11.3 Un conseil pour le debug

Ajoute une fonction `hexdump()` dans ton projet. Pouvoir imprimer n'importe
quel buffer octet par octet, avec l'offset et l'ASCII en vis-à-vis, c'est
**la** compétence qui te sauvera des heures de debug.

```
0000   aa bb cc dd ee ff 00 11  22 33 44 55 08 06 00 01  |........"3DU....|
0010   08 00 06 04 00 02 00 11  22 33 44 55 c0 a8 01 01  |........"3DU....|
0020   00 00 00 00 00 00 c0 a8  01 2a                    |.........*      |
```

---

## 12. C++23 — Les features qui sauvent

### 12.1 std::expected — Gérer l'erreur sans exception

```cpp
#include <expected>

auto parse_args(int argc, char* argv[]) -> std::expected<Config, std::string> {
    if (argc < 5)
        return std::unexpected("Usage: ./inquisitor <victim_ip> <gateway_ip> <interface>");
    Config cfg;
    // remplir cfg...
    return cfg;  // retourne l'objet valide
}

// Utilisation élégante :
auto result = parse_args(argc, argv);
if (!result) {
    std::cerr << "Erreur : " << result.error() << '\n';
    return 1;
}
Config& cfg = *result;  // safe : on sait que c'est valide
```

> **Pourquoi c'est mieux que les exceptions ?** `std::expected` rend le
> chemin d'erreur **explicite** dans le type de retour. Le compilateur
> t'oblige à vérifier si ça a réussi avant d'accéder à la valeur.
> C'est le « Either monad » de la programmation fonctionnelle, en C++.

### 12.2 std::jthread — Un thread qui se ferme tout seul

```cpp
#include <thread>

std::jthread worker([](std::stop_token token) {
    while (!token.stop_requested()) {
        do_work();
        std::this_thread::sleep_for(std::chrono::milliseconds(200));
    }
    // token.stop_requested() devient true quand le destructeur est appelé
});

// Pas besoin de worker.join() !
// Le destructeur de jthread appelle request_stop() puis join() automatiquement.
```

> **Avant C++20** : il fallait gérer `std::thread` manuellement, appeler
> `.join()` dans tous les chemins de code (y compris en cas d'exception),
> sous peine de `std::terminate`. `jthread` règle tout ça. C'est du RAII
> appliqué aux threads.

### 12.3 std::latch et std::barrier — Synchroniser sans peine

```cpp
std::latch ready{3};   // 3 threads doivent arriver avant de continuer
std::barrier sync{2};  // 2 threads se synchronisent à chaque itération

// Dans un thread :
ready.arrive_and_wait();  // attend que les 3 threads soient là
// ... tout le monde continue ...

// Dans un thread :
sync.arrive_and_wait();   // point de rendez-vous cyclique
```

### 12.4 Contraintes du projet (formateur !)

Le sujet impose quelques restrictions. C'est délibéré : ça t'oblige à réfléchir
plutôt qu'à copier-coller.

- **Pas de `for`** — tout en `while`. C'est un excellent exercice pour comprendre
  la mécanique des boucles et l'équivalence entre `for(;;)` et `while()`.

```cpp
// Au lieu de :
for (int i = 0; i < argc; ++i) { ... }

// Écrire :
int i = 0;
while (i < argc) {
    // ...
    ++i;
}
```

- **Pas de ternaire `? :`** — utiliser `if/else`. Ça force à écrire du code
  plus lisible et à ne pas cacher de la logique dans des expressions compactes.

```cpp
// Au lieu de :
std::string status = connected ? "online" : "offline";

// Écrire :
std::string status;
if (connected) {
    status = "online";
} else {
    status = "offline";
}
```

---

## 13. COMMANDES LINUX — Le couteau suisse du réseau

### 13.1 Réseau & debug

```bash
# Voir la table ARP de ta machine (vérifier si l'empoisonnement a pris)
arp -a
ip neigh show

# Voir les interfaces réseau et leur MAC
ip link show
ifconfig
cat /sys/class/net/eth0/address

# Sniffer pour débugger — le meilleur ami du développeur réseau
tcpdump -i eth0 -XX 'arp or port 21'
#         │       │    └─ filtre BPF : ARP + FTP control
#         │       └─ afficher en hexadécimal ET en ASCII
#         └─ interface à écouter

tcpdump -i eth0 -nn -v 'arp'
#              │   │   └─ filtre : que l'ARP
#              │   └─ verbeux (détaille chaque champ)
#              └─ pas de résolution DNS (plus rapide, plus lisible)
```

### 13.2 Docker

```bash
# Build propre (sans cache)
docker-compose build --no-cache

# Lancer en arrière-plan
docker-compose up -d

# Voir les logs en temps réel
docker-compose logs -f

# Entrer dans un conteneur pour débugger
docker exec -it inquisitor_attacker_1 /bin/bash

# Arrêter et supprimer les volumes
docker-compose down -v

# Inspecter les réseaux Docker
docker network ls
docker network inspect inquisitor_lan
```

### 13.3 Compilation

```bash
# Compiler avec libpcap
g++ -std=c++23 -Wall -Wextra -O2 \
    -o inquisitor src/*.cpp \
    $(pcap-config --cflags --libs)

# pcap-config donne les flags nécessaires pour ton système
pcap-config --cflags  # → -I/usr/include/pcap
pcap-config --libs    # → -lpcap
```

### 13.4 Debug & profiling

```bash
# Vérifier les fuites mémoire
valgrind --leak-check=full ./inquisitor ...

# Envoyer un signal à un processus
kill -INT <PID>     # CTRL+C (arrêt propre si handler)
kill -TERM <PID>    # arrêt propre
kill -KILL <PID>    # bourrin, imparable

# Lister tous les signaux disponibles
kill -l
```

---

## 14. GLOSSAIRE — Les mots à connaître

| Terme | Définition | Pourquoi c'est important pour toi |
|-------|-----------|----------------------------------|
| **ARP** | Address Resolution Protocol (RFC 826, 1982). Résout IP→MAC sur un réseau local | C'est la cible de ton attaque principale |
| **ARP spoofing** | Empoisonnement du cache ARP par envoi de fausses réponses | Ton arme n°1 pour le MITM |
| **Full-duplex** | Spoofing dans les deux sens (victime↔gateway) | Sans ça, tu ne vois que la moitié du trafic |
| **BPF** | Berkeley Packet Filter — langage de filtrage exécuté dans le noyau | Pour ne capturer que ce qui t'intéresse |
| **libpcap** | Bibliothèque de capture réseau (moteur de tcpdump) | Ton outil pour écouter le réseau |
| **Raw socket** | Socket `AF_PACKET` permettant de forger ses propres trames | Ton outil pour émettre des ARP forgées |
| **MITM** | Man-In-The-Middle — interception du trafic entre deux parties | L'objectif final de l'attaque |
| **RAII** | Resource Acquisition Is Initialization — libération automatique via destructeur | Pour que sockets et handles se ferment tout seuls |
| **Promiscuous mode** | Mode où l'interface capture TOUT le trafic, pas seulement le sien | Sans ça, tu ne vois que tes propres paquets |
| **TTL** | Time To Live — durée de vie d'une entrée dans le cache ARP (~30-60s) | Détermine ta fréquence d'empoisonnement |
| **MTU** | Maximum Transmission Unit — taille max du payload (1500 pour Ethernet) | Pour ne pas fragmenter tes paquets |
| **CRLF** | Carriage Return + Line Feed (`\r\n`) — fin de ligne FTP | Pour parser correctement les commandes |
| **Endianness** | Ordre des octets en mémoire (big-endian réseau vs little-endian x86) | Pour ne pas avoir `0x0008` au lieu de `0x0800` |
| **RFC** | Request For Comments — les documents standards de l'Internet | La source de vérité ultime (RFC 826 pour ARP, 959 pour FTP) |

---

## 15. CHECK-LIST DE DÉMARRAGE

Avant d'écrire une ligne de code, assure-toi de pouvoir répondre à ces questions.
Si tu bloques sur l'une d'elles, relis la section correspondante.

1. [ ] Quelle est la différence entre une **trame Ethernet** et un **paquet IP** ?
2. [ ] Pourquoi **ARP** est-il nécessaire sur un réseau local ? Que se passerait-il sans lui ?
3. [ ] Comment un **ARP reply forgé** trompe-t-il une machine ? Pourquoi n'y a-t-il pas de vérification ?
4. [ ] Pourquoi le **full-duplex** est-il nécessaire pour un MITM complet ?
5. [ ] Quel est le rôle du **canal de contrôle FTP** (port 21) par rapport au **canal de données** ?
6. [ ] À quoi sert le **mode promiscuous** dans libpcap ? Pourquoi est-il indispensable pour nous ?
7. [ ] Pourquoi les **signaux** doivent-ils être traités avec précaution ? Que peut-on faire dans un handler ?
8. [ ] Comment fonctionne le **restore ARP** et pourquoi est-il indispensable avant de quitter ?
9. [ ] Qu'est-ce que l'**endianness** et pourquoi faut-il `htons()` avant d'écrire un port dans une trame ?
10. [ ] Comment parser un paquet reçu : dans quel ordre traverser les couches Ethernet → IP → TCP → FTP ?

---

> **Tu n'as pas besoin de tout savoir par cœur.**
> Ce document est fait pour être lu, relu, annoté, et gardé sous le coude.
> Chaque fois que tu bloques, reviens ici et lis la section correspondante.
> Le réseau, c'est une langue — ça s'apprend par immersion. Bon courage.