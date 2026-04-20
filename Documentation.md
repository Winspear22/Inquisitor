Documentation Simplifiée : Projet Inquisitor
Ce guide explique les concepts de base nécessaires pour comprendre et réaliser l'exercice d'ARP Spoofing et d'interception FTP.

1. Le Protocole ARP (Address Resolution Protocol)
C'est quoi ?
Sur un réseau local, les machines communiquent grâce à leur adresse MAC (physique), pas directement via leur adresse IP. L'ARP est l'annuaire qui fait le lien : "Qui a l'IP 192.168.1.1 ? Répondez à la MAC AA:BB:CC..."

Le problème
L'ARP n'a pas de mémoire et ne vérifie rien. Si tu envoies un message à une machine en disant "C'est moi, l'IP 192.168.1.1, ma MAC est XX:YY:ZZ", elle te croit et met à jour son "annuaire" (le cache ARP) sans poser de questions.

2. L'ARP Spoofing (ou Poisoning)
Le but est de devenir "l'homme au milieu" (Man-In-The-Middle).

Empoisonner la Cible : Tu dis à l'ordinateur de la victime : "Je suis le Routeur".
Empoisonner le Routeur : Tu dis au routeur : "Je suis la Victime".
Résultat : Tout le trafic entre la victime et Internet passe par TON ordinateur. Tu es le facteur qui peut lire le courrier avant de le donner au vrai destinataire.

3. Le Protocole FTP (File Transfer Protocol)
Pourquoi FTP ?
C'est un vieux protocole. Sa particularité est qu'il envoie tout en clair (sans chiffrement).

Si l'utilisateur tape son mot de passe, tu le vois passer en texte.
Si l'utilisateur télécharge un fichier, tu vois le nom du fichier et son contenu passer.
Dans ce projet, on te demande d'extraire les noms des fichiers qui circulent.

4. Libpcap (Packet Capture)
C'est quoi ?
C'est une bibliothèque qui permet de "sniffer" le réseau. Imagine un filet de pêche qui attrape tous les paquets qui passent sur ta carte réseau.

Comment ça marche ?
Ouvrir l'interface : Dire à libpcap d'écouter sur eth0 ou wlan0.
Mettre un filtre : Dire "Je ne veux que le trafic qui va vers le port 21 (FTP)".
Analyser : Pour chaque paquet attrapé, tu lis les données pour trouver les commandes FTP comme RETR (télécharger) ou STOR (envoyer).
5. Pourquoi utiliser Docker ?
Les "Raw Sockets" (envoyer des paquets forgés à la main) demandent des privilèges Root. Docker permet de créer un réseau virtuel isolé pour faire tes tests sans risquer de perturber ton vrai réseau domestique.