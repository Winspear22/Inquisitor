# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    Dockerfile                                         :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: adnen <adnen@student.42.fr>                +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2026/06/28 15:13:50 by adnen             #+#    #+#              #
#    Updated: 2026/06/28 16:18:16 by adnen            ###   ########.fr        #
#                                                                              #
# **************************************************************************** #

FROM debian:12-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends vsftpd && \
    rm -rf /var/lib/apt/lists/*

# Crée un dossier partagé avec un fichier test
RUN mkdir -p /var/ftp && \
    echo "flag{ftp_intercepted}" > /var/ftp/secret.txt && \
    chmod 555 /var/ftp

# Crée l'utilisateur FTP (Debian : --disabled-password au lieu de -D)
RUN adduser --disabled-password --gecos "" user1 && \
    echo "user1:pass1" | chpasswd

# Empêche l'accès shell (Debian : usermod au lieu de chsh)
RUN usermod -s /sbin/nologin user1

# Crée le dossier de configuration AVANT d'écrire dedans
RUN mkdir -p /etc/vsftpd && \
    echo "listen=YES"           >  /etc/vsftpd/vsftpd.conf && \
    echo "anonymous_enable=NO"  >> /etc/vsftpd/vsftpd.conf && \
    echo "local_enable=YES"     >> /etc/vsftpd/vsftpd.conf && \
    echo "write_enable=YES"     >> /etc/vsftpd/vsftpd.conf && \
    echo "local_umask=022"      >> /etc/vsftpd/vsftpd.conf && \
    echo "pasv_enable=YES"      >> /etc/vsftpd/vsftpd.conf && \
    echo "pasv_min_port=30000"  >> /etc/vsftpd/vsftpd.conf && \
    echo "pasv_max_port=30009"  >> /etc/vsftpd/vsftpd.conf && \
    echo "seccomp_sandbox=NO"   >> /etc/vsftpd/vsftpd.conf

EXPOSE 21 30000-30009
CMD ["vsftpd", "/etc/vsftpd/vsftpd.conf"]