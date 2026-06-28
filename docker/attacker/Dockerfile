# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    Dockerfile                                         :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: adnen <adnen@student.42.fr>                +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2026/06/28 15:43:07 by adnen             #+#    #+#              #
#    Updated: 2026/06/28 16:01:23 by adnen            ###   ########.fr        #
#                                                                              #
# **************************************************************************** #

FROM debian:12-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends g++ libpcap-dev make && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . .

RUN make fclean && make

CMD ["sh", "-c", "sleep infinity"]

#CMD ["./inquisitor", "ftp_client", "192.168.100.1"]
#                      victime       gateway (routeur Docker)