# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    Makefile                                           :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: adnen <adnen@student.42.fr>                +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2026/04/20 22:35:43 by adnen             #+#    #+#              #
#    Updated: 2026/04/20 22:38:00 by adnen            ###   ########.fr        #
#                                                                              #
# **************************************************************************** #

NAME		= inquisitor

CXX			= g++
CXXFLAGS	= -Wall -Wextra -Werror -std=c++23
LIBS		= -lpcap

SRC			= main.cpp
OBJ			= $(SRC:.cpp=.o)

all: $(NAME)

$(NAME): $(OBJ)
	$(CXX) $(CXXFLAGS) $(OBJ) -o $(NAME) $(LIBS)

%.o: %.cpp
	$(CXX) $(CXXFLAGS) -c $< -o $@

clean:
	rm -f $(OBJ)

fclean: clean
	rm -f $(NAME)

re: fclean all

bonus: all

.PHONY: all clean fclean re bonus docker-build up down it

# Docker commands
docker-build:
	docker-compose build

up:
	docker-compose up -d

down:
	docker-compose down

it:
	docker exec -it inquisitor_attacker bash
