# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    Makefile                                           :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: adnen <adnen@student.42.fr>                +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2025/01/15 14:30:00 by adaloui           #+#    #+#              #
#    Updated: 2026/06/28 15:24:36 by adnen            ###   ########.fr        #
#                                                                              #
# **************************************************************************** #

# === Target executable ===
NAME		:= inquisitor

# === Compiler & flags ===
CXX			:= g++
CXXFLAGS	:= -std=c++23 -Wall -Wextra -Werror -O2 -g
INCLUDES	:= -I.
LDFLAGS		:= -L/usr/lib/x86_64-linux-gnu $(shell pcap-config --libs 2>/dev/null || echo "-lpcap")
CFLAGS_EXT	:= $(shell pcap-config --cflags 2>/dev/null)

# === Directories ===
SRCDIR		:= .
OBJDIR		:= obj

# === Source files ===
SRCS		:= $(wildcard $(SRCDIR)/*.cpp)
OBJS		:= $(SRCS:$(SRCDIR)/%.cpp=$(OBJDIR)/%.o)

# === Colors ===
RESET		:= \033[0m
BOLD		:= \033[1m
RED			:= \033[31m
GREEN		:= \033[32m
YELLOW		:= \033[33m
BLUE		:= \033[34m
MAGENTA		:= \033[35m
CYAN		:= \033[36m
WHITE		:= \033[37m

# === Total files counter ===
TOTAL		:= $(words $(SRCS))
COUNT		:= 0

# === Phony targets ===
.PHONY: all clean fclean re debug \
        docker-build docker-up docker-down docker-logs docker-clean \
        help

# === Default target ===
all: $(NAME)

# === Link executable ===
$(NAME): $(OBJS)
	@printf "$(BLUE)$(BOLD)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(BLUE)$(BOLD)║$(RESET)  $(CYAN)Linking $(BOLD)$(NAME)$(RESET)...\n"
	@printf "$(BLUE)$(BOLD)╚══════════════════════════════════════════════════════════╝$(RESET)\n"
	@$(CXX) $(CXXFLAGS) $(INCLUDES) $(CFLAGS_EXT) -o $@ $^ $(LDFLAGS)
	@printf "$(GREEN)$(BOLD)✓ Compilation réussie : $(NAME)$(RESET)\n"
	@printf "$(GREEN)  Objets  : $(TOTAL) fichiers compilés$(RESET)\n"
	@printf "$(GREEN)  Binaire : ./$(NAME)$(RESET)\n"

# === Compile .cpp → .o ===
$(OBJDIR)/%.o: $(SRCDIR)/%.cpp
	@mkdir -p $(OBJDIR)
	@$(eval COUNT=$(shell echo $$(($(COUNT) + 1))))
	@printf "$(YELLOW)[$(COUNT)/$(TOTAL)]$(RESET) $(MAGENTA)Compiling$(RESET) $<...\r"
	@$(CXX) $(CXXFLAGS) $(INCLUDES) $(CFLAGS_EXT) -c -o $@ $<
	@if [ "$(COUNT)" = "$(TOTAL)" ]; then \
		printf "%-80s\r" ""; \
	fi

# === Remove object files ===
clean:
	@printf "$(RED)$(BOLD)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(RED)$(BOLD)║$(RESET)  $(YELLOW)Cleaning object files...$(RESET)\n"
	@printf "$(RED)$(BOLD)╚══════════════════════════════════════════════════════════╝$(RESET)\n"
	@rm -rf $(OBJDIR)
	@printf "$(GREEN)✓ Objets supprimés$(RESET)\n"

# === Remove objects + binary ===
fclean: clean
	@printf "$(RED)$(BOLD)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(RED)$(BOLD)║$(RESET)  $(YELLOW)Removing executable...$(RESET)\n"
	@printf "$(RED)$(BOLD)╚══════════════════════════════════════════════════════════╝$(RESET)\n"
	@rm -f $(NAME)
	@printf "$(GREEN)✓ Exécutable supprimé$(RESET)\n"

# === Full rebuild ===
re: fclean all

# === Debug build ===
debug: CXXFLAGS += -DDEBUG -g3 -O0
debug: re
	@printf "$(MAGENTA)⚠ Debug build avec -g3 -O0$(RESET)\n"

# === Docker targets ===
docker-build:
	@printf "$(BLUE)$(BOLD)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(BLUE)$(BOLD)║$(RESET)  $(CYAN)Building Docker images...$(RESET)\n"
	@printf "$(BLUE)$(BOLD)╚══════════════════════════════════════════════════════════╝$(RESET)\n"
	docker-compose build --no-cache
	@printf "$(GREEN)✓ Images Docker construites$(RESET)\n"

docker-up:
	@printf "$(BLUE)$(BOLD)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(BLUE)$(BOLD)║$(RESET)  $(CYAN)Starting Docker containers...$(RESET)\n"
	@printf "$(BLUE)$(BOLD)╚══════════════════════════════════════════════════════════╝$(RESET)\n"
	docker-compose up -d
	@printf "$(GREEN)✓ Conteneurs lancés$(RESET)\n"

docker-down:
	@printf "$(RED)$(BOLD)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(RED)$(BOLD)║$(RESET)  $(YELLOW)Stopping Docker containers...$(RESET)\n"
	@printf "$(RED)$(BOLD)╚══════════════════════════════════════════════════════════╝$(RESET)\n"
	docker-compose down
	@printf "$(GREEN)✓ Conteneurs arrêtés$(RESET)\n"

docker-logs:
	@printf "$(CYAN)Docker logs (CTRL+C to exit):$(RESET)\n"
	docker-compose logs -f

docker-clean: docker-down
	@printf "$(RED)$(BOLD)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(RED)$(BOLD)║$(RESET)  $(YELLOW)Removing Docker volumes & networks...$(RESET)\n"
	@printf "$(RED)$(BOLD)╚══════════════════════════════════════════════════════════╝$(RESET)\n"
	docker-compose down -v
	docker system prune -f
	@printf "$(GREEN)✓ Environnement Docker nettoyé$(RESET)\n"

# === Help ===
help:
	@printf "$(BOLD)$(CYAN)╔══════════════════════════════════════════════════════════╗$(RESET)\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(WHITE)INQUISITOR — Makefile Help$(RESET)\n"
	@printf "$(BOLD)$(CYAN)╠══════════════════════════════════════════════════════════╣$(RESET)\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(GREEN)make$(RESET)              Compile le projet\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(GREEN)make clean$(RESET)         Supprime les fichiers objets\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(GREEN)make fclean$(RESET)        Supprime objets + exécutable\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(GREEN)make re$(RESET)            Recompile depuis zéro\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(GREEN)make debug$(RESET)         Compile en mode debug (-g3 -O0)\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(YELLOW)make docker-build$(RESET)  Construit les images Docker\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(YELLOW)make docker-up$(RESET)     Lance les conteneurs\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(YELLOW)make docker-down$(RESET)   Arrête les conteneurs\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(YELLOW)make docker-logs$(RESET)   Affiche les logs Docker\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(YELLOW)make docker-clean$(RESET)  Supprime conteneurs + volumes\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)  $(MAGENTA)make help$(RESET)          Affiche cette aide\n"
	@printf "$(BOLD)$(CYAN)║$(RESET)\n"
	@printf "$(BOLD)$(CYAN)╚══════════════════════════════════════════════════════════╝$(RESET)\n"