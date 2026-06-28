# PROJET INQUISITOR — DÉCOUPAGE PÉDAGOGIQUE

> **Objectif** : Maîtriser l'ARP spoofing full‑duplex, le sniffing FTP avec libpcap, et la gestion propre des ressources sous Linux, le tout en C++23, sans `for` ni ternaire, avec un Makefile et Docker.

Chaque exercice est conçu pour être **testable indépendamment**. Plus tu découpes finement, plus tu rassures le jury sur ta compréhension.

---

## SOMMAIRE

1. [Environnement de développement & outils](#1-environnement-de-développement--outils)
2. [Parsing & validation des arguments](#2-parsing--validation-des-arguments)
3. [Structures de données](#3-structures-de-données)
4. [ARP spoofing (émission)](#4-arp-spoofing-émission)
5. [Sniffing passif avec libpcap](#5-sniffing-passif-avec-libpcap)
6. [Filtrage ARP & FTP en temps réel](#6-filtrage-arp--ftp-en-temps-réel)
7. [Parsing du protocole FTP](#7-parsing-du-protocole-ftp)
8. [Gestion des signaux & restore ARP](#8-gestion-des-signaux--restore-arp)
9. [Intégration & orchestration](#9-intégration--orchestration)
10. [Dockerfile, docker‑compose & Makefile](#10-dockerfile-docker-compose--makefile)
11. [Tests & validation](#11-tests--validation)
12. [Bonus : mode verbose (-v)](#12-bonus--mode-verbose--v)

---

## 1. ENVIRONNEMENT DE DÉVELOPPEMENT & OUTILS

### 1.1 Objectif
Disposer d’un bac à sable reproductible où tu peux casser la table ARP sans flinguer ton réseau perso.

### 1.2 Concepts
- **Conteneurisation** : isoler les processus réseau (client FTP, serveur FTP, ton programme).
- **Compilation C++23** : `g++-13` ou `clang++-17` avec `-std=c++23`.
- **libpcap** : bibliothèque de capture de paquets (filtrage BPF, callback par paquet).
- **Permissions raw sockets** : nécessite `CAP_NET_RAW` ou `--privileged` dans Docker.

### 1.3 Marche à suivre
1. Installer Docker Desktop ou Podman.
2. Créer une image Debian/Ubuntu minimale avec `g++`, `make`, `libpcap-dev`, `vsftpd`, `ftp`.
3. Vérifier que `pcap-config --cflags --libs` fonctionne dans le conteneur.

### 1.4 Tips de pro
- Utilise un **Makefile** qui construit l’image, lance les conteneurs et exécute ton programme.
- Monte le code source en volume pour éviter de rebuild à chaque modif.
- Active `CAP_NET_RAW` plutôt que `--privileged` (plus propre, plus secure).

---

## 2. PARSING & VALIDATION DES ARGUMENTS

### 2.1 Objectif
Récupérer `<IP-src> <MAC-src> <IP-target> <MAC-target>` (et `-v`) et garantir qu’ils sont syntaxiquement corrects.

### 2.2 Concepts
- **IPv4** : 4 octets en notation décimale pointée.
- **MAC** : 6 octets en hexadécimal (format `xx:xx:xx:xx:xx:xx` ou `xx-xx-xx-xx-xx-xx`).
- **Validation précoce** : *fail fast*, on ne lance rien si les arguments sont pourris.

### 2.3 Prototypes
```cpp
struct Args {
    std::string ip_src;
    std::string mac_src;
    std::string ip_target;
    std::string mac_target;
    bool verbose = false;
};

auto parse_args(int argc, char* argv[]) -> std::expected<Args, std::string>;
auto is_valid_ipv4(const std::string& s) -> bool;
auto is_valid_mac(const std::string& s) -> bool;
```

> ⚠️ Pas de `for` : utilise `while` pour itérer sur `argv` et pour parcourir les caractères.

### 2.4 Pseudo‑code
```
fonction parse_args(argc, argv):
    args = {}
    i = 1
    tant que i < argc:
        si argv[i] == "-v":
            args.verbose = vrai
            i += 1
            continuer
        si args.ip_src est vide:
            args.ip_src = argv[i]
        sinon si args.mac_src est vide:
            args.mac_src = argv[i]
        sinon si args.ip_target est vide:
            args.ip_target = argv[i]
        sinon si args.mac_target est vide:
            args.mac_target = argv[i]
        sinon:
            retourne erreur "trop d'arguments"
        i += 1
    valider chaque champ avec is_valid_ipv4 / is_valid_mac
    retourne args
```

### 2.5 Tips de pro
- Utilise `std::expected` (C++23) pour gérer les erreurs sans exceptions.
- Écris d’abord les validateurs et **teste‑les unitairement** (même sans réseau).
- Accepte les deux séparateurs MAC (`:` et `-`), c’est plus user‑friendly.

---

## 3. STRUCTURES DE DONNÉES

### 3.1 Objectif
Définir proprement les paquets que tu vas manipuler, en respectant les champs binaires des protocoles.

### 3.2 Concepts
- **Packed struct** : garantit l’absence de padding entre les champs (obligatoire pour du raw socket).
- **Endianness** : les champs réseau sont en *big‑endian* ; utiliser `htons()` / `ntohs()`.
- **ARP header** : `ar_hrd`, `ar_pro`, `ar_hln`, `ar_pln`, `ar_op`, adresses source et cible.
- **Ethernet header** : `ether_dhost`, `ether_shost`, `ether_type`.

### 3.3 Structures à définir
```cpp
#pragma pack(push, 1)
struct EthernetHeader {
    uint8_t  dest[6];
    uint8_t  src[6];
    uint16_t ethertype;   // 0x0806 pour ARP, 0x0800 pour IP
};

struct ArpPacket {
    uint16_t htype;        // 1 = Ethernet
    uint16_t ptype;        // 0x0800 = IPv4
    uint8_t  hlen;         // 6
    uint8_t  plen;         // 4
    uint16_t oper;         // 1 = request, 2 = reply
    uint8_t  sha[6];       // sender MAC
    uint8_t  spa[4];       // sender IP
    uint8_t  tha[6];       // target MAC (0 pour request)
    uint8_t  tpa[4];       // target IP
};

struct ArpFrame {
    EthernetHeader eth;
    ArpPacket      arp;
};
#pragma pack(pop)
```

### 3.4 Tips de pro
- Utilise `static_assert(sizeof(ArpPacket) == 28)` pour vérifier l’absence de padding.
- Prépare une fonction `mac_from_string(str, out[6])` utilisée partout.
- Sépare bien les structures **réseau** (binaires) des structures **métier** (ex: `FtpSession`).

---

## 4. ARP SPOOFING (ÉMISSION)

### 4.1 Objectif
Envoyer des réponses ARP forgées à la cible **et** à la passerelle (full‑duplex) pour leur faire croire que tu es l’autre machine.

### 4.2 Concepts
- **Full‑duplex spoofing** : spoof la cible en se faisant passer pour la gateway, **et** spoof la gateway en se faisant passer pour la cible.
- **Raw socket** : `socket(AF_PACKET, SOCK_RAW, htons(ETH_P_ARP))`.
- **Interface réseau** : il faut connaître l’index (`if_nametoindex`) et sa MAC réelle.
- **Réémission périodique** : la table ARP a un TTL, il faut renvoyer toutes les ~2 secondes.

### 4.3 Prototypes
```cpp
class ArpSpoofer {
public:
    ArpSpoofer(const std::string& iface, const Args& args);
    auto start() -> bool;
    auto stop() -> void;
private:
    auto build_arp_reply(const uint8_t* target_mac,
                         const uint8_t* target_ip,
                         const uint8_t* spoofed_ip) -> ArpFrame;
    auto send_frame(const ArpFrame& frame) -> void;
    int sock_fd_;
    std::string iface_;
    Args args_;
    uint8_t my_mac_[6];
};
```

### 4.4 Pseudo‑code
```
fonction demarrer_spoofing(spoofer):
    obtenir index de l'interface (if_nametoindex)
    créer socket AF_PACKET, SOCK_RAW, ETH_P_ARP
    construire trame Ethernet:
        dest = MAC cible
        src  = MAC attaquant
        type = 0x0806
    construire paquet ARP reply:
        oper = 2
        sha  = MAC attaquant
        spa  = IP usurpée (gateway pour la cible, cible pour gateway)
        tha  = MAC cible
        tpa  = IP cible
    envoyer avec sendto() vers l'interface
    refaire toutes les 2 secondes dans un thread dédié
```

### 4.5 Tips de pro
- Utilise `std::jthread` (C++20) pour le thread d’envoi périodique, c’est RAII et auto‑joinable.
- Stocke l’état (running/stopped) dans un `std::atomic<bool>`.
- Teste d’abord dans un réseau isolé avec `arp -a` pour voir l’empoisonnement.

---

## 5. SNIFFING PASSIF AVEC LIBPCAP

### 5.1 Objectif
Capturer tout le trafic qui transite par ton interface, sans rien émettre, juste pour apprendre libpcap.

### 5.2 Concepts
- **pcap_open_live** : ouvre une session de capture sur une interface.
- **pcap_loop** : boucle infinie qui appelle un callback pour chaque paquet reçu.
- **pcap_setfilter** : compile et installe un filtre BPF pour ne garder que certains paquets.
- **Filtre BPF** : ex. `arp` pour les paquets ARP, `port 21` pour le FTP control.

### 5.3 Prototypes
```cpp
class Sniffer {
public:
    Sniffer(const std::string& iface, const std::string& filter_expr);
    auto start() -> void;  // bloque dans pcap_loop
    auto stop() -> void;   // appelé depuis le gestionnaire de signal
private:
    static void packet_handler(u_char* user,
                               const struct pcap_pkthdr* header,
                               const u_char* data);
    pcap_t* handle_;
};
```

### 5.4 Pseudo‑code
```
fonction initialiser_sniffer(iface, filtre):
    handle = pcap_open_live(iface, 65535, 1, 1000, errbuf)
    si handle == nullptr: erreur
    pcap_compile(handle, &bpf, filtre, 0, PCAP_NETMASK_UNKNOWN)
    pcap_setfilter(handle, &bpf)
    lancer pcap_loop(handle, 0, packet_handler, this)
```

### 5.5 Tips de pro
- Active le mode non‑bloquant (`pcap_setnonblock`) si tu veux interrompre proprement avec un signal.
- Pour stopper `pcap_loop`, utilise `pcap_breakloop()` depuis un autre thread ou un signal handler.
- Teste avec un filtre `ip` d’abord, puis affine avec `port 21`.

---

## 6. FILTRAGE ARP & FTP EN TEMPS RÉEL

### 6.1 Objectif
Ne garder que les paquets ARP (pour debug) et FTP (port 21) parmi tout le bruit réseau.

### 6.2 Concepts
- **BPF** : `arp or (tcp port 21)`.
- **Callback pcap** : tu reçois l’octet par octet, tu dois parser Ethernet → IP → TCP → payload.
- **Reconstruction de session** : il faut suivre les numéros de séquence TCP pour extraire les commandes FTP complètes.

### 6.3 Prototypes
```cpp
struct FtpSession {
    std::string client_ip;
    std::string server_ip;
    uint16_t    client_port;
    uint16_t    server_port;
    std::string buffer;   // data en cours de réception
};

class FtpTracker {
public:
    auto process_packet(const u_char* data, int len) -> void;
    auto get_sessions() -> std::vector<FtpSession>&;
private:
    auto parse_ethernet(const u_char* data) -> const u_char*; // retourne IP header
    auto parse_ip(const u_char* data) -> const u_char*;       // retourne TCP header
    auto parse_tcp(const u_char* data, FtpSession& session) -> const u_char*; // retourne payload
    std::unordered_map<std::string, FtpSession> sessions_; // clé = "ip:port"
};
```

### 6.4 Pseudo‑code
```
callback paquet(user, header, data):
    si le paquet n'est pas un paquet IP: ignorer
    extraire IP src, IP dst, proto
    si proto != TCP: ignorer
    extraire port src, port dst
    si port != 21 et port != ftp_data: ignorer
    identifier session par (ip client, ip serveur, ports)
    concaténer payload dans le buffer de la session
    chercher des lignes terminées par "\r\n"
    pour chaque ligne complète:
        parser commande FTP
        afficher si pertinent
```

### 6.5 Tips de pro
- Utilise `std::unordered_map` pour les sessions, la clé combinant IP+ports.
- Gère le réassemblage TCP minimal : tu n’as pas besoin de tout le flux, juste les commandes.
- Pour le mode mandatory, filtre uniquement les commandes qui contiennent des noms de fichiers (`STOR`, `RETR`, `LIST`, `NLST`).

---

## 7. PARSING DU PROTOCOLE FTP

### 7.1 Objectif
Extraire les noms de fichiers échangés (mandatory) et, en bonus, le trafic complet + login.

### 7.2 Concepts
- **Commandes FTP** : `USER`, `PASS`, `STOR`, `RETR`, `LIST`, `NLST`, `PORT`, `QUIT`, etc.
- **Codes de réponse** : `220`, `331`, `230`, `150`, `226`, etc.
- **Data connection** : le port de données est négocié via `PORT` (mode actif) ou `PASV` (mode passif).

### 7.3 Prototypes
```cpp
enum class FtpCommand {
    USER, PASS, STOR, RETR, LIST, NLST, PORT, PASV, QUIT, UNKNOWN
};

struct FtpLine {
    bool is_command;        // true = client → serveur, false = réponse
    FtpCommand cmd;
    std::string raw;        // ligne brute
    std::string filename;   // si pertinent (STOR, RETR)
};

auto parse_ftp_line(const std::string& line) -> std::optional<FtpLine>;
```

### 7.4 Pseudo‑code
```
fonction parse_ftp_line(ligne):
    si ligne commence par un chiffre (réponse): retourne pas de fichier
    sinon (commande):
        token = premier mot de la ligne
        si token == "STOR" ou "RETR" ou "LIST" ou "NLST":
            filename = deuxième mot
            retourne FtpLine{cmd, ligne, filename}
        si token == "USER" ou "PASS":
            si verbose: afficher (attention à ne pas logguer le mdp en clair si exigé)
        retourne FtpLine{cmd, ligne, ""}
```

### 7.5 Tips de pro
- Tokenise avec `std::istringstream` et `while(getline(...))` — pas de `for`.
- Pour le mandatory, affiche uniquement quand `filename` est non vide.
- Pour le bonus, affiche chaque ligne précédée de `[CLIENT]` ou `[SERVEUR]`, y compris `USER`/`PASS`.

---

## 8. GESTION DES SIGNAUX & RESTORE ARP

### 8.1 Objectif
Intercepter CTRL+C (`SIGINT`), arrêter proprement le spoofing, et restaurer les tables ARP des victimes.

### 8.2 Concepts
- **Signal handler** : fonction appelée de manière asynchrone ; ne peut pas faire grand‑chose (pas de lock, pas d’allocation).
- **Restore ARP** : envoyer une réponse ARP **légitime** avec les vraies MAC.
- **Nettoyage RAII** : s’assurer que même en cas de crash, on restore.

### 8.3 Prototypes
```cpp
class SignalHandler {
public:
    static SignalHandler& instance();
    auto register_signals() -> void;
    auto wait_for_signal() -> void;
    auto is_stopping() -> bool { return stop_flag_.load(); }
private:
    std::atomic<bool> stop_flag_{false};
};

auto restore_arp(const Args& args, const std::string& iface) -> void;
```

### 8.4 Pseudo‑code
```
instance globale SignalHandler

gestionnaire_signal(sig):
    instance().stop_flag_ = true

fonction restore_arp(args, iface):
    envoyer ARP reply:
        pour la cible:
            spa = vraie IP gateway
            sha = vraie MAC gateway (à stocker avant l'attaque)
        pour la gateway:
            spa = vraie IP cible
            sha = vraie MAC cible
    envoyer 3-4 fois pour être sûr
    fermer le socket
```

### 8.5 Tips de pro
- Sauvegarde les vraies MAC **avant** de lancer le spoofing (requêtes ARP légitimes ou `ioctl`).
- Le signal handler doit être le plus court possible ; fais le vrai boulot dans le thread principal en vérifiant `is_stopping()` régulièrement.
- Utilise `std::atexit` ou un destructeur de classe globale pour le restore de dernier recours.

---

## 9. INTÉGRATION & ORCHESTRATION

### 9.1 Objectif
Faire cohabiter l’émission (ARP spoofing) et la capture (sniffing) dans un même programme sans blocage.

### 9.2 Concepts
- **Multithreading** : 1 thread pour le spoofing périodique, 1 thread pour le sniffing (pcap_loop), le main thread gère le signal.
- **Partage de données thread‑safe** : le `FtpTracker` est protégé par un `std::mutex`.
- **Arrêt coordonné** : quand le signal arrive, on arrête le spoofing, puis le sniffing, puis on restore.

### 9.3 Pseudo‑code
```
fonction main():
    parser les arguments
    initialiser FtpTracker et ArpSpoofer
    thread spoof = lancer ArpSpoofer::start() dans un std::jthread
    thread sniff = lancer Sniffer::start() dans un std::jthread
    attendre le signal (sleep ou condition_variable)
    signaler l'arrêt aux threads
    rejoindre les threads
    restore_arp()
    retourner 0
```

### 9.4 Tips de pro
- Utilise `std::latch` ou `std::barrier` (C++20) pour synchroniser le démarrage des threads.
- Chaque thread possède son propre `try/catch` et loggue les erreurs plutôt que de crasher.
- Le main thread peut simplement faire un `std::this_thread::sleep_for(1s)` en boucle en vérifiant le flag d’arrêt — pas de `while(true)` vide brûlant le CPU.

---

## 10. DOCKERFILE, DOCKER‑COMPOSE & MAKEFILE

### 10.1 Objectif
Fournir un environnement clé‑en‑main où l’examinateur lance `make` et tout démarre.

### 10.2 Concepts
- **Dockerfile** : image avec ton programme compilé + serveur FTP (`vsftpd`).
- **docker‑compose.yaml** : trois services : `attacker`, `victim`, `gateway` (ou deux + un réseau).
- **Makefile** : règles `all`, `build`, `run`, `clean`, `fclean`, `re`.

### 10.3 Structure typique
```
├── Dockerfile.attacker
├── Dockerfile.victim
├── docker-compose.yaml
├── Makefile
├── src/
│   ├── main.cpp
│   ├── args.cpp
│   ├── arp_spoofer.cpp
│   ├── sniffer.cpp
│   ├── ftp_parser.cpp
│   └── signal_handler.cpp
└── include/
    └── ...
```

### 10.4 Tips de pro
- Crée un réseau Docker interne (`driver: bridge`) avec des IP fixes pour simplifier les tests.
- Le FTP server victime peut être un `vsftpd` configuré pour accepter les connexions anonymes.
- Ajoute une règle `healthcheck` dans Docker‑compose pour attendre que le serveur FTP soit prêt avant de lancer l’attaque.
- `make run` doit lancer `docker-compose up --build` automatiquement.

---

## 11. TESTS & VALIDATION

### 11.1 Objectif
Prouver que ton programme empoisonne bien la table ARP et voit les fichiers FTP échangés.

### 11.2 Plan de test
1. **Avant attaque** : `arp -a` montre les vraies MAC.
2. **Lancement** : exécuter `./inquisitor 192.168.1.100 aa:bb:cc:dd:ee:ff 192.168.1.1 11:22:33:44:55:66`
3. **Pendant attaque** :
   - Dans le conteneur victime : `arp -a` doit montrer la MAC de l’attaquant pour l’IP de la gateway.
   - Depuis le client FTP, se connecter au serveur et faire `put fichier.txt`, `get autre.txt`.
4. **Résultat attendu** : ton programme affiche `[FTP] fichier.txt` et `[FTP] autre.txt`.
5. **Après CTRL+C** : `arp -a` doit montrer les vraies MAC restaurées.

### 11.3 Script de test automatisé
```bash
#!/bin/bash
# test_script.sh – à lancer dans le conteneur attacker
./inquisitor 10.0.0.2 aa:bb:cc:dd:ee:ff 10.0.0.1 00:11:22:33:44:55 &
PID=$!
sleep 2
# Vérifier ARP table
arp -a | grep "10.0.0.1" | grep "aa:bb:cc:dd:ee:ff" || echo "FAIL: ARP not poisoned"
# Lancer un transfert FTP
ftp -n 10.0.0.2 <<EOF
user ftp ftp
put testfile.txt
get testfile.txt
quit
EOF
sleep 1
kill -INT $PID
wait $PID
# Vérifier restore
arp -a | grep "10.0.0.1" | grep "00:11:22:33:44:55" || echo "FAIL: ARP not restored"
```

### 11.4 Tips de pro
- Utilise `tcpdump` dans le conteneur attaquant pour debugger en parallèle.
- Rédige un fichier `TESTS.md` avec captures d’écran ou logs.
- Teste avec des noms de fichiers contenant des espaces (bonus si tu les gères).

---

## 12. BONUS : MODE VERBOSE (-v)

### 12.1 Objectif
Afficher **tout** le trafic FTP : commandes, réponses, login/mot de passe.

### 12.2 Spécifications
- Ligne préfixée par `[CLIENT]` ou `[SERVER]`.
- Pour `USER` et `PASS`, afficher clairement les identifiants.
- Afficher aussi les réponses du serveur (codes 220, 230, etc.).
- Gérer les commandes `PORT` et `PASV` pour comprendre le canal de données.

### 12.3 Pseudo‑code
```
si args.verbose:
    pour chaque ligne FTP:
        si ligne est une commande FTP:
            imprimer "[CLIENT] " + ligne
        sinon si ligne est une réponse:
            imprimer "[SERVER] " + ligne
        si cmd == USER ou PASS:
            imprimer "[CREDENTIALS] " + contenu
```

### 12.4 Tips de pro
- Pense à ne pas afficher le mot de passe en clair si le sujet l’interdit (ici c’est demandé, donc OK).
- Le mode verbose doit être un **strict superset** du mandatory ; les noms de fichiers restent affichés en plus.
- Teste avec un client FTP interactif pour voir tout l’échange.

---

## RESSOURCES & RÉFÉRENCES

- **RFC 826** (ARP) : https://datatracker.ietf.org/doc/html/rfc826
- **RFC 959** (FTP) : https://datatracker.ietf.org/doc/html/rfc959
- **libpcap man** : `man 3 pcap`
- **Raw sockets** : `man 7 raw`, `man 7 packet`
- **Docker networking** : https://docs.docker.com/network/

---

## CHECK-LIST AVANT SOUTENANCE

- [ ] Parsing robuste (adresses invalides détectées)
- [ ] Spoofing full‑duplex confirmé avec `arp -a`
- [ ] Fichiers FTP affichés en temps réel
- [ ] Restauration ARP après CTRL+C
- [ ] Aucun crash, aucune fuite mémoire (valgrind)
- [ ] Pas de `for`, pas de ternaire
- [ ] C++23, libpcap, Makefile, Docker
- [ ] Tests automatisés documentés
- [ ] Bonus `-v` fonctionnel (si tenté)

---

> **T’inquiète, tout le monde galère sur ARP au début. Le jury veut voir que tu as compris la mécanique, pas que tu as pondu un code parfait du premier coup. Explique chaque étape avec tes mots, montre tes tests, et ça passera crème.**