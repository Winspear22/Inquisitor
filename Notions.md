# NOTIONS — Projet Inquisitor

> Fiche de survie : tout ce qu'il faut savoir sans se taper les RFC. Chaque section = une brique du projet.

---

## 1. PROTOCOLES RÉSEAU (couches OSI)

### 1.1 Ethernet (couche 2 — liaison)

La **trame Ethernet** transporte les paquets sur le câble.

| Champ  | Taille | Rôle |
|--------|--------|------|
| `dest` | 6 octets | MAC destinataire |
| `src`  | 6 octets | MAC émettrice |
| `ethertype` | 2 octets | Protocole encapsulé : `0x0800` = IPv4, `0x0806` = ARP |

- **adresse MAC** : 6 octets, unique par interface, notée `aa:bb:cc:dd:ee:ff`.
- La trame complète max fait 1518 octets (MTU 1500 + en-tête 14 + FCS 4).

### 1.2 ARP — Address Resolution Protocol (RFC 826)

**But** : savoir quelle MAC correspond à une IP donnée sur un réseau local.

| Champ   | Taille | Rôle |
|---------|--------|------|
| `htype` | 2o | Type matériel (1 = Ethernet) |
| `ptype` | 2o | Type protocole (0x0800 = IPv4) |
| `hlen`  | 1o | Taille adresse matérielle (6) |
| `plen`  | 1o | Taille adresse protocole (4) |
| `oper`  | 2o | Opération : **1** = request, **2** = reply |
| `sha`   | 6o | Sender Hardware Address (MAC source) |
| `spa`   | 4o | Sender Protocol Address (IP source) |
| `tha`   | 6o | Target Hardware Address (MAC cible, 0 dans une request) |
| `tpa`   | 4o | Target Protocol Address (IP cible) |

- Taille totale : **28 octets** (sans l'en-tête Ethernet, 42 avec).
- Une machine qui reçoit une **reply** MAJ sa table ARP sans vérifier si elle a fait une request → c'est la faille exploitée.

#### Déroulement d'une requête légitime
```
Alice veut parler à 192.168.1.1.
1. Alice broadcast : "Qui a 192.168.1.1 ?" (ARP request, oper=1, tha=00:00:00:00:00:00)
2. Bob répond : "192.168.1.1 est en aa:bb:cc:dd:ee:ff" (ARP reply, oper=2, sha=MAC_Bob)
3. Alice stocke l'association dans sa table ARP.
```

#### ARP spoofing
```
Attaquant envoie en continu des ARP reply forgées :
  → À la victime : "L'IP de la gateway est à MA_MAC" (spa=IP_gateway, sha=MAC_attaquant)
  → À la gateway : "L'IP de la victime est à MA_MAC" (spa=IP_victime, sha=MAC_attaquant)
Le trafic passe par l'attaquant → Man-in-the-Middle.
```

### 1.3 IPv4 (couche 3 — réseau)

En-tête IPv4 (20 octets minimum) :

| Champ | Position | Rôle |
|-------|----------|------|
| Version + IHL | 0 | `0x45` pour IPv4, IHL=5 (20o) |
| Total Length | 2 | Taille totale du datagramme |
| Protocol | 9 | `0x06` = TCP, `0x01` = ICMP |
| Source IP | 12 | IP émettrice (4o) |
| Dest IP | 16 | IP destinataire (4o) |

### 1.4 TCP (couche 4 — transport)

En-tête TCP (20 octets minimum) :

| Champ | Taille | Rôle |
|-------|--------|------|
| Source Port | 2o | Port de l'émetteur |
| Dest Port | 2o | Port du destinataire |
| Seq Number | 4o | Numéro de séquence |
| Data Offset | 4 bits | Taille de l'en-tête en mots de 32 bits |
| SYN, ACK, FIN, RST | flags | Contrôle de connexion |

- **Port 21** : FTP commande (control)
- **Port 20** : FTP données (data, mode actif)

### 1.5 FTP — File Transfer Protocol (RFC 959)

Protocole **texte** (commandes en clair), 2 canaux :

| Canal | Rôle |
|-------|------|
| Control (port 21) | Commandes et réponses |
| Data (port 20 ou aléatoire) | Transfert des fichiers |

Chaque ligne se termine par `\r\n` (CRLF).

#### Principales commandes (client → serveur)
| Commande | Signification |
|----------|--------------|
| `USER toto` | Identifiant |
| `PASS mdp` | Mot de passe |
| `STOR fichier` | Upload |
| `RETR fichier` | Téléchargement |
| `LIST` | Liste les fichiers (passe par le canal data) |
| `NLST` | Liste simplifiée (noms seuls) |
| `PORT a,b,c,d,p1,p2` | Mode actif : le client écoute sur a.b.c.d:p1*256+p2 |
| `PASV` | Mode passif : le serveur donne le port data |
| `QUIT` | Déconnexion |
| `CWD dossier` | Change de répertoire |
| `PWD` | Affiche le répertoire courant |

#### Principales réponses (serveur → client)
| Code | Signification |
|------|--------------|
| `220` | Prêt |
| `331` | User OK, demande mot de passe |
| `230` | Connecté |
| `150` | Ouverture connexion data |
| `226` | Transfert terminé |
| `221` | Déconnexion |

---

## 2. COMMANDES LINUX ESSENTIELLES

### 2.1 Réseau & debug

```bash
# Voir la table ARP
arp -a
ip neigh show

# Voir les interfaces
ip link show
ifconfig

# MAC d'une interface
ip link show eth0 | grep ether
cat /sys/class/net/eth0/address

# Sniffer le trafic (debug)
tcpdump -i eth0 -XX 'arp or port 21'
tcpdump -i eth0 -nn -v 'arp'
```

### 2.2 Docker

```bash
# Build sans cache
docker-compose build --no-cache

# Lancer en arrière-plan
docker-compose up -d

# Voir les logs
docker-compose logs -f

# Exécuter un shell dans un conteneur
docker exec -it inquisitor_attacker_1 /bin/bash

# Arrêter et nettoyer
docker-compose down -v

# Voir les réseaux Docker
docker network ls
docker network inspect inquisitor_lan
```

### 2.3 Compilation

```bash
# Compiler avec libpcap
g++ -std=c++23 -Wall -Wextra -O2 \
    -o inquisitor src/*.cpp \
    $(pcap-config --cflags --libs)

# pcap-config retourne les flags nécessaires
pcap-config --cflags  # → -I/usr/include/pcap
pcap-config --libs    # → -lpcap
```

### 2.4 Divers

```bash
# Vérifier les fuites mémoire
valgrind --leak-check=full ./inquisitor ...

# Envoyer un signal à un processus
kill -INT <PID>     # CTRL+C
kill -TERM <PID>    # arrêt propre

# Lister les signaux disponibles
kill -l
```

---

## 3. FONCTIONS & APPELS SYSTÈME

### 3.1 Sockets raw (émission ARP)

```c
#include <sys/socket.h>
#include <linux/if_packet.h>
#include <net/if.h>
#include <arpa/inet.h>
#include <unistd.h>
```

| Fonction | Rôle |
|----------|------|
| `socket(AF_PACKET, SOCK_RAW, htons(ETH_P_ARP))` | Créer un socket raw pour envoyer des trames ARP |
| `ioctl(sockfd, SIOCGIFINDEX, &ifreq)` | Obtenir l'index d'une interface à partir de son nom |
| `ioctl(sockfd, SIOCGIFHWADDR, &ifreq)` | Obtenir la MAC d'une interface |
| `sendto(sockfd, buffer, len, 0, (sockaddr*)&addr, sizeof(addr))` | Envoyer une trame sur l'interface |
| `close(sockfd)` | Fermer le socket |
| `htons()` / `ntohs()` | Conversion host → network short (16 bits) |
| `htonl()` / `ntohl()` | Conversion host → network long (32 bits) |

#### Structure sockaddr_ll (adresse de socket link-layer)
```c
struct sockaddr_ll {
    unsigned short sll_family;    // AF_PACKET
    unsigned short sll_protocol;  // ETH_P_ARP (en network byte order)
    int            sll_ifindex;   // index de l'interface
    // autres champs mis à zéro
};
```

### 3.2 libpcap (sniffing)

```c
#include <pcap.h>
```

| Fonction | Rôle |
|----------|------|
| `pcap_open_live(device, snaplen, promisc, timeout_ms, errbuf)` | Ouvrir une capture |
| `pcap_setfilter(handle, &bpf_program)` | Appliquer un filtre BPF |
| `pcap_compile(handle, &bpf, filter_str, optimize, netmask)` | Compiler une chaîne en filtre BPF |
| `pcap_loop(handle, cnt, callback, user_data)` | Boucle de capture (bloquante) |
| `pcap_breakloop(handle)` | Interrompt `pcap_loop` |
| `pcap_close(handle)` | Ferme la capture |
| `pcap_datalink(handle)` | Retourne le type de couche liaison (ex: DLT_EN10MB) |
| `pcap_setnonblock(handle, 1, errbuf)` | Passe en mode non-bloquant |

#### Signature du callback de pcap_loop
```cpp
void callback(u_char *user,             // pointeur utilisateur (ton objet)
              const struct pcap_pkthdr *hdr,  // métadonnées du paquet
              const u_char *data);            // octets bruts du paquet

struct pcap_pkthdr {
    struct timeval ts;  // timestamp
    bpf_u_int32 caplen;  // taille capturée
    bpf_u_int32 len;     // taille réelle
};
```

#### Filtres BPF utiles
| Filtre | Capture |
|--------|---------|
| `arp` | Paquets ARP uniquement |
| `tcp port 21` | FTP control |
| `arp or (tcp port 21)` | Les deux |
| `host 192.168.1.1` | Traffic d'une IP |
| `tcp` | Tout le TCP |

> **Timing** : `timeout_ms` dans `pcap_open_live` = délai max sans paquet avant retour. Utile pour ne pas bloquer indéfiniment quand on veut vérifier un flag d'arrêt.

### 3.3 Signaux

```cpp
#include <csignal>
#include <atomic>

// Enregistrer un handler
std::signal(SIGINT, handler);   // CTRL+C
std::signal(SIGTERM, handler);  // kill

// Handler typique (asynchrone, restrictions strictes !)
extern std::atomic<bool> g_stop;
void handler(int sig) {
    g_stop.store(true);  // safe : lock-free
    // NE PAS faire : cout, malloc, lock, condition_variable, etc.
}
```

| Signal | Déclenché par |
|--------|---------------|
| `SIGINT` | CTRL+C |
| `SIGTERM` | `kill` (défaut) |
| `SIGKILL` | `kill -9` (imparable) |
| `SIGSEGV` | Segmentation fault |

**Règle d'or** : le handler ne fait **rien** à part lever un flag atomique. Le traitement se fait dans le thread principal.

---

## 4. STRUCTURES DE DONNÉES CLÉS (RAPPEL)

### 4.1 Trame Ethernet + ARP (42 octets)

```
Octets : [Ethernet 14] [ARP 28]
         dst(6) src(6) type(2) htype(2) ptype(2) hlen(1) plen(1) oper(2)
         sha(6) spa(4) tha(6) tpa(4)
```

### 4.2 Trame Ethernet + IP + TCP + Payload

```
[Ethernet 14] [IP 20] [TCP 20+] [Payload]
```

Parsing dans `pcap_handler` :
1. Skip 14 octets → début IP.
2. Lire IHL (4 bits de poids faible du 1er octet) → taille en-tête IP = IHL × 4.
3. Skip IP header → début TCP.
4. Lire Data Offset (4 bits de poids fort du 12e octet) → taille en-tête TCP = DO × 4.
5. Skip TCP header → début payload FTP.

### 4.3 Conversion adresses (utilitaires)

```cpp
// "192.168.1.1" → uint32_t
inet_pton(AF_INET, str.c_str(), &ip_binaire);

// uint32_t → "192.168.1.1"
inet_ntop(AF_INET, &ip_binaire, buf, INET_ADDRSTRLEN);

// "aa:bb:cc:dd:ee:ff" → uint8_t[6]
// Faire manuellement avec std::istringstream et std::hex
// ou sscanf(buf, "%hhx:%hhx:%hhx:%hhx:%hhx:%hhx", ...)

// uint8_t[6] → "aa:bb:cc:dd:ee:ff"
snprintf(buf, 18, "%02x:%02x:%02x:%02x:%02x:%02x", m[0], m[1], ...);
```

---

## 5. C++23 — POINTS À MAÎTRISER

### 5.1 std::expected (gestion d'erreur sans exception)

```cpp
#include <expected>

auto parse_args(int argc, char* argv[]) -> std::expected<Args, std::string> {
    if (argc < 5)
        return std::unexpected("Pas assez d'arguments");
    return args;
}

// Utilisation :
auto result = parse_args(argc, argv);
if (!result) {
    std::cerr << "Erreur : " << result.error() << '\n';
    return 1;
}
Args args = *result;
```

### 5.2 std::jthread (thread RAII)

```cpp
#include <thread>

std::jthread t([](std::stop_token stoken) {
    while (!stoken.stop_requested()) {
        std::this_thread::sleep_for(std::chrono::seconds(2));
    }
});
// Pas besoin de t.join(); le destructeur le fait.
```

### 5.3 std::atomic & synchronisation

```cpp
std::atomic<bool> running{true};
std::latch ready{3};     // 3 threads doivent arriver
std::barrier sync{2};    // 2 threads se synchronisent
```

### 5.4 Contraintes du projet

- **Pas de `for`** : tout faire avec `while`. Itération classique :
  ```cpp
  int i = 0;
  while (i < argc) {
      // ...
      ++i;
  }
  ```
- **Pas de ternaire `? :`** : utiliser `if/else`.

---

## 6. GLOSSAIRE RAPIDE

| Terme | Définition |
|-------|-----------|
| **ARP** | Protocole de résolution IP→MAC (couche 2.5) |
| **ARP spoofing** | Empoisonnement de la table ARP par envoi de fausses réponses |
| **Full-duplex** | Spoofing dans les deux sens (victime↔gateway) |
| **BPF** | Berkeley Packet Filter — langage de filtrage de paquets |
| **libpcap** | Bibliothèque C de capture réseau (utilisée par tcpdump) |
| **Raw socket** | Socket permettant de forger ses propres trames (niveau 2) |
| **MITM** | Man In The Middle — interception du trafic entre deux parties |
| **RAII** | Resource Acquisition Is Initialization — libération auto via destructeur |
| **Promiscuous mode** | Mode où l'interface capture tout le trafic, pas seulement le sien |
| **TTL** | Time To Live — durée de vie d'une entrée dans la table ARP (~30-60s) |
| **MTU** | Maximum Transmission Unit — taille max d'une trame (1500 pour Ethernet) |
| **CRLF** | `\r\n` — fin de ligne dans le protocole FTP |

---

## 7. POINTS DE BLOCAGE FRÉQUENTS

| Problème | Solution probable |
|----------|-------------------|
| `socket()` retourne -1 | Oublié `CAP_NET_RAW` ou `--privileged` dans Docker |
| `pcap_open_live` échoue | Interface inexistante ou permissions insuffisantes |
| Les paquets ARP ne partent pas | Vérifier `ifreq.ifr_ifindex`, `sockaddr_ll` bien rempli |
| `pcap_loop` ne voit rien | Filtre BPF trop restrictif ou pas en mode promiscuous |
| Le restore ARP ne fonctionne pas | Envoyer plusieurs fois, MAC légitimes mal stockées |
| Crash dans le signal handler | Handler trop complexe → utiliser `std::atomic<bool>` uniquement |
| FTP ligne coupée en deux | Buffer TCP incomplet → accumuler jusqu'à `\r\n` |

---

> **Reste zen.** Toutes ces notions, tu les maîtriseras une par une en codant chaque module. Personne n'est né avec la RFC 826 gravée dans le crâne.