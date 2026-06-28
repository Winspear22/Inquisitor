# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    Dockerfile                                         :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: adnen <adnen@student.42.fr>                +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2026/06/28 15:43:11 by adnen             #+#    #+#              #
#    Updated: 2026/06/28 15:54:25 by adnen            ###   ########.fr        #
#                                                                              #
# **************************************************************************** #

FROM debian:12-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends ftp && \
    rm -rf /var/lib/apt/lists/*

# Script de connexion automatique (boucle infinie pour que l'attaquant ait du trafic)
RUN echo "#!/bin/sh"                                 >  /ftp_client.sh && \
    echo "sleep 3"                                  >> /ftp_client.sh && \
    echo "while true; do"                           >> /ftp_client.sh && \
    echo "    echo '=== Connexion FTP ==='"         >> /ftp_client.sh && \
    echo "    ftp -n ftp_server 21 << 'EOF'"        >> /ftp_client.sh && \
    echo "    user user1 pass1"                     >> /ftp_client.sh && \
    echo "    ls"                                   >> /ftp_client.sh && \
    echo "    get secret.txt"                       >> /ftp_client.sh && \
    echo "    quit"                                 >> /ftp_client.sh && \
    echo "    EOF"                                  >> /ftp_client.sh && \
    echo "    echo '=== Transfert terminé, attente 30s ==='" >> /ftp_client.sh && \
    echo "    sleep 30"                             >> /ftp_client.sh && \
    echo "done"                                     >> /ftp_client.sh && \
    chmod +x /ftp_client.sh

CMD ["sh", "/ftp_client.sh"]