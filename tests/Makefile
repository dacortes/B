################################################################################
#                               COLOR DEFINITIONS                              #
################################################################################
END = \033[m
RED = \033[31m
GREEN = \033[32m
YELLOW = \033[33m
BLUE = \033[34m
LIGTH = \033[1m
DARK = \033[2m
ITALIC = \033[3m

SUCCESS = $(LIGTH)$(GREEN)[SUCCESS]$(END)
WARNING = $(LIGTH)$(YELLOW)[WARNING]$(END)
INFO = $(LIGTH)$(BLUE)[INFO]$(END)
ERROR = $(LIGTH)$(RED)[ERROR]$(END)

################################################################################
#                               BUILD VARIABLES                                #
################################################################################

NAME = tests-B
CFLAGS = -Wall -Wextra -Werror
CLEAR = $(OBJ_DIR) $(DEP_DIR)
RMV = rm -rf

SRC_DIR   = src

OBJ_DIR   = .obj
DEP_DIR   = .dep

SUB_DIR_OBJ := $(OBJ_DIR)/errors $(OBJ_DIR)/file $(OBJ_DIR)/cases
SUB_DIR_DEP := $(DEP_DIR)/errors $(DEP_DIR)/file $(DEP_DIR)/cases

ERROR_DIR = $(SRC_DIR)/errors
FILE_DIR = $(SRC_DIR)/file
CASES_DIR = $(SRC_DIR)/cases

SOURCES = errors/errors.c file/file.c cases/cases.c main.c

OBJS = $(addprefix $(OBJ_DIR)/, $(SOURCES:.c=.o))
DEPS = $(addprefix $(DEP_DIR)/, $(SOURCES:.c=.d))

INCLUDES := $(addprefix -I, $(ERROR_DIR))
INCLUDES += $(addprefix -I, $(FILE_DIR))
INCLUDES += $(addprefix -I, $(CASES_DIR))

################################################################################
#                               DEFAULT TARGET                                 #
################################################################################

all: $(NAME) ## Default rule, compiles all. Called with make, also.

################################################################################
#                               HELP TARGET                                    #
################################################################################

help: ## Display this help message with available targets.
	@echo "$(INFO) Available targets:$(END)"
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / \
	{printf "  $(LIGTH)%-20s$(END) %s\n", $$1, $$2}' $(MAKEFILE_LIST)

################################################################################
#                               DIRECTORY CREATION                             #
################################################################################

define create_dirs
	@for dir in $(1); do \
		if [ -d "$$dir" ]; then \
			printf " -- The directory already exists: %s\n" "$$dir"; \
		else \
			mkdir -p "$$dir" && printf " -- Created directory: %s\n" "$$dir"; \
		fi; \
	done
endef

################################################################################
#                               TEST BUILD RULES                               #
################################################################################
$(OBJ_DIR):
	$(call create_dirs, $(OBJ_DIR) $(SUB_DIR_OBJ))

$(DEP_DIR):
	$(call create_dirs, $(DEP_DIR) $(SUB_DIR_DEP))

$(OBJ_DIR)/%.o: $(SRC_DIR)/%.c $(DEP_DIR) | $(OBJ_DIR) Makefile
	$(CC) $(CFLAGS) $(INCLUDES) -MMD -MF $(DEP_DIR)/$*.d -c $< -o $@

$(NAME): $(OBJS)
	@if $(CC) $(CFLAGS) $(OBJS) -o $(NAME); then \
		printf "$(SUCCESS) Binary $(NAME) created\n"; \
	else \
		printf "$(ERROR) Failed to create binary $(NAME)\n"; \
		exit 1; \
	fi

test: $(NAME) ## Build and run the test suite
	@./$(NAME)

################################################################################
#                               CLEANUP TARGETS                                #
################################################################################

clean: ## Remove all build objects, test runner, and kernel binary.
	@printf "$(INFO) Cleaning build artifacts...\n"
	@$(foreach dir,$(CLEAR),\
	    if [ -d "$(dir)" ]; then printf "  Remove  $(dir)\n"; rm -rf "$(dir)"; \
	    else printf "$(WARNING) Object directory: $(dir) not found\n";\
	    fi;)
	@printf "$(SUCCESS) Clean complete\n"

fclean: clean ## Perform a full cleanup
	@printf "$(INFO) Cleaning all generated files...\n"
	@if [ -f $(NAME) ]; then \
	    printf " Remove program: $(NAME)\n"; \
	    $(RMV) $(NAME); \
	else \
	    printf "$(WARNING) Program: $(NAME) not found\n"; \
	fi;

################################################################################
#                               REBUILD TARGET                                 #
################################################################################

re: fclean all ## Rebuild everything from mod1 (equivalent to fclean followed by all).
-include $(DEPS)
.SILENT:

################################################################################
#                               PHONY TARGETS                                  #
################################################################################
.PHONY: all clean fclean help re test
