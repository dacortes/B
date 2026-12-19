%{
#include <symbol_table.h>
#include <buffer.h>
#include <labels.h>
#include <errors.h>

#include <string.h>

void yyerror(const char *s);
int yylex(void);
int yywrap(void);
extern FILE *yyin;

#ifdef DEBUG
#define LOG(fmt, ...) fprintf(stderr, "[LOG] " fmt "\n", ##__VA_ARGS__)
#else
#define LOG(fmt, ...) ((void)0)
#endif


int		local_offset = 0;
int		param_offset = 8;
int		var_count = 0;
int		arg_count = 0;

#define CALL_STACK_DEPTH 256

/* Preserve the outer argument count across nested calls. */
static int arg_count_stack[CALL_STACK_DEPTH];
static int call_depth;

char	*current_function = NULL;
char	*current_epilogue = NULL;

enum compound_op {
	COMPOUND_ADD,
	COMPOUND_SUB,
	COMPOUND_MUL,
	COMPOUND_DIV,
	COMPOUND_MOD,
	COMPOUND_AND,
	COMPOUND_OR,
	COMPOUND_XOR,
	COMPOUND_SHL,
	COMPOUND_SHR
};

struct global_decl {
	char *name;
	int count;
	int *values;
	struct global_decl *next;
};

static struct global_decl *global_list;
static struct global_decl *global_tail;
static int *global_values;
static int global_value_count;
static int global_value_cap;

/* Reset the initializer list collected for the next global declaration. */
static void reset_global_values(void)
{
	free(global_values);
	global_values = NULL;
	global_value_count = 0;
	global_value_cap = 0;
}

/* Append one value to the pending global initializer list. */
static void add_global_value(int value)
{
	int cap;
	int *values;

	if (global_value_count < global_value_cap) {
		global_values[global_value_count++] = value;
		return;
	}
	cap = global_value_cap ? global_value_cap * 2 : 8;
	values = realloc(global_values, cap * sizeof(*values));
	if (!values) {
		fprintf(stderr, "Error: memory allocation failed\n");
		exit(1);
	}
	global_values = values;
	global_value_cap = cap;
	global_values[global_value_count++] = value;
}

/* Queue a parsed global for emission in the data section. */
static void queue_global(char *name, int count, int *values)
{
	struct global_decl *decl = calloc(1, sizeof(*decl));

	if (!decl || !values) {
		fprintf(stderr, "Error: memory allocation failed\n");
		exit(1);
	}
	decl->name = strdup(name);
	decl->count = count;
	decl->values = values;
	if (!decl->name) {
		fprintf(stderr, "Error: memory allocation failed\n");
		exit(1);
	}
	if (global_tail)
		global_tail->next = decl;
	else
		global_list = decl;
	global_tail = decl;
}

/* Print queued globals before the text section and release their storage. */
static void emit_globals(void)
{
	struct global_decl *decl = global_list;

	if (!decl)
		return;
	fprintf(stdout, ".data\n");
	while (decl) {
		struct global_decl *next = decl->next;
		int i;

		fprintf(stdout, ".globl %s\n%s:\n\t.long ", decl->name,
			decl->name);
		for (i = 0; i < decl->count; i++)
			fprintf(stdout, "%s%d", i ? ", " : "", decl->values[i]);
		fprintf(stdout, "\n");
		free(decl->name);
		free(decl->values);
		free(decl);
		decl = next;
	}
	global_list = NULL;
	global_tail = NULL;
}

/* Emit the operation and store for a compound assignment. */
static void emit_compound_op(enum compound_op op)
{
	switch (op) {
	case COMPOUND_ADD:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\tadd eax, ebx\n");
		break;
	case COMPOUND_SUB:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\tsub ebx, eax\n");
		emit("\tmov eax, ebx\n");
		break;
	case COMPOUND_MUL:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\timul eax, ebx\n");
		break;
	case COMPOUND_DIV:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\txchg eax, ebx\n");
		emit("\tmov edx, 0\n");
		emit("\tidiv ebx\n");
		break;
	case COMPOUND_MOD:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\txchg eax, ebx\n");
		emit("\tmov edx, 0\n");
		emit("\tidiv ebx\n");
		emit("\tmov eax, edx\n");
		break;
	case COMPOUND_AND:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\tand eax, ebx\n");
		break;
	case COMPOUND_OR:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\tor eax, ebx\n");
		break;
	case COMPOUND_XOR:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\txor eax, ebx\n");
		break;
	case COMPOUND_SHL:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\tmov ecx, eax\n");
		emit("\tmov eax, ebx\n");
		emit("\tshl eax, cl\n");
		break;
	case COMPOUND_SHR:
		emit("\tmov ebx, DWORD PTR [edi]\n");
		emit("\tmov ecx, eax\n");
		emit("\tmov eax, ebx\n");
		emit("\tshr eax, cl\n");
		break;
	}
	emit("\tmov DWORD PTR [edi], eax\n");
}

#define IF_LABEL_STACK_DEPTH 256
#define LOOP_LABEL_STACK_DEPTH 256

/* Label stacks keep nested if and loop statements independent. */
static char *if_else_stack[IF_LABEL_STACK_DEPTH];
static char *if_end_stack[IF_LABEL_STACK_DEPTH];
static int if_depth;

static char *loop_start_stack[LOOP_LABEL_STACK_DEPTH];
static char *loop_end_stack[LOOP_LABEL_STACK_DEPTH];
static char *loop_continue_stack[LOOP_LABEL_STACK_DEPTH];
static char *loop_body_stack[LOOP_LABEL_STACK_DEPTH];
static int loop_depth;

static void pop_if_labels(void)
{
	if_depth--;
	free(if_else_stack[if_depth]);
	free(if_end_stack[if_depth]);
}

static void pop_loop_labels(void)
{
	int depth = --loop_depth;

	if (loop_continue_stack[depth] != loop_start_stack[depth])
		free(loop_continue_stack[depth]);
	free(loop_start_stack[depth]);
	free(loop_end_stack[depth]);
	free(loop_body_stack[depth]);
}

%}

%union {
	int num;
	char *str;
}

%token <str> IDENTIFIER STRING INDIRECT_CALL
%token <num> NUMBER
%destructor { free($$); } <str>
%token AUTO EXTRN IF ELSE WHILE FOR BREAK CONTINUE RETURN
%token EQ NE LE GE AND OR
%token INC DEC
%token LSHIFT RSHIFT
%token ADD_ASSIGN SUB_ASSIGN MUL_ASSIGN DIV_ASSIGN MOD_ASSIGN
%token AND_ASSIGN OR_ASSIGN XOR_ASSIGN SHL_ASSIGN SHR_ASSIGN
%token OLD_ADD_ASSIGN OLD_SUB_ASSIGN OLD_MUL_ASSIGN OLD_DIV_ASSIGN OLD_MOD_ASSIGN
%token OLD_AND_ASSIGN OLD_OR_ASSIGN OLD_XOR_ASSIGN OLD_SHL_ASSIGN OLD_SHR_ASSIGN

%type <num> expression_opt compound_operator signed_number

%nonassoc IFX
%nonassoc ELSE

%left '=' ADD_ASSIGN SUB_ASSIGN MUL_ASSIGN DIV_ASSIGN MOD_ASSIGN AND_ASSIGN OR_ASSIGN XOR_ASSIGN SHL_ASSIGN SHR_ASSIGN OLD_ADD_ASSIGN OLD_SUB_ASSIGN OLD_MUL_ASSIGN OLD_DIV_ASSIGN OLD_MOD_ASSIGN OLD_AND_ASSIGN OLD_OR_ASSIGN OLD_XOR_ASSIGN OLD_SHL_ASSIGN OLD_SHR_ASSIGN
%left OR
%left AND
%left '|'
%left '^'
%left '&'
%left EQ NE
%left '<' '>' LE GE
%left LSHIFT RSHIFT
%left '+' '-'
%left '*' '/' '%'
%right UMINUS
%right '!'
%right ADDR_OF DEREF
%right INC DEC

%start program

%%

program:
	extern_def function_list
	{
		LOG("program -> extern_def function_list");
		if (!functionExists("main")) {
			fprintf(stderr, "Error: 'main' function not found\n");
			yyerror("Main function missing");
			YYERROR;
		} else {
			fprintf(stdout, ".intel_syntax noprefix\n");
			emit_globals();
			fprintf(stdout, ".text\n");
			flush_output();
			clear_buffer();
		}
	}
	;

extern_def:
	%empty
	{
		LOG("extern_def -> empty");
	}
	| extern_def EXTRN extern_list ';'
	{
		LOG("extern_def -> extern_def EXTRN extern_list ';'");
	}
	;

extern_list:
	IDENTIFIER
	{
		if (!variableExists($1, NULL) && addVariable($1, NULL) == ERROR)
			YYERROR;
		emit("\t.extern %s\n", $1);
	}
	| extern_list ',' IDENTIFIER
	{
		if (!variableExists($3, NULL) && addVariable($3, NULL) == ERROR)
			YYERROR;
		emit("\t.extern %s\n", $3);
	}
	;

function_list:
	function_def
	{
		LOG("function_list -> function_def");
	}
	| global_decl
	{
		LOG("function_list -> global_decl");
	}
	| function_list function_def
	{
		LOG("function_list -> function_list function_def");
	}
	| function_list global_decl
	{
		LOG("function_list -> function_list global_decl");
	}
	;

global_decl:
	IDENTIFIER signed_number ';'
	{
		int *values;

		LOG("global_decl -> IDENTIFIER signed_number ';'");
		if (addVariable($1, NULL) == ERROR)
			YYERROR;
		values = malloc(sizeof(*values));
		if (!values) {
			fprintf(stderr, "Error: memory allocation failed\n");
			exit(1);
		}
		values[0] = $2;
		queue_global($1, 1, values);
	}
	| IDENTIFIER '[' NUMBER ']' { reset_global_values(); } number_list ';'
	{
		LOG("global_decl -> IDENTIFIER '[' NUMBER ']' number_list ';'");
		if (addVariable($1, NULL) == ERROR)
			YYERROR;
		set_variable_array($1, NULL);
		queue_global($1, global_value_count, global_values);
		global_values = NULL;
		global_value_count = 0;
		global_value_cap = 0;
	}
	;

number_list:
	signed_number
	{
		add_global_value($1);
	}
	| number_list ',' signed_number
	{
		add_global_value($3);
	}
	;

signed_number:
	NUMBER
	{
		$$ = $1;
	}
	| '-' NUMBER
	{
		$$ = -$2;
	}
	;

func_head:
	IDENTIFIER '('
	{
		local_offset = 0;
		param_offset = 8;
		current_function = strdup($1);
		current_epilogue = new_label(".L");
		emit(".globl %s\n", $1);
		emit("%s:\n", $1);
		/* Function descriptor cell points to code entry. */
		emit("\t.long %s + 4\n", $1);
		emit("\tenter 0, 0\n");
	}
	;

function_def:
	func_head ')' block
	{
		LOG("function_def -> func_head ')' block");

		if (addFuntion(current_function) == ERROR) {
			fprintf(stderr, "Error: Function '%s' already defined\n", current_function);
			yyerror("Duplicate function definition");
			free(current_function);
			current_function = NULL;
			clear_buffer();
			YYERROR;
		}

		emit("%s:\n", current_epilogue);
		emit("\tleave\n");
		emit("\tret\n");
		free(current_epilogue);
		current_epilogue = NULL;

		free(current_function);
		current_function = NULL;
	}
	| func_head parameter_list ')' block
	{
		LOG("function_def -> func_head parameter_list ')' block");

		if (addFuntion(current_function) == ERROR) {
			fprintf(stderr, "Error: Function '%s' already defined\n", current_function);
			yyerror("Duplicate function definition");
			free(current_function);
			current_function = NULL;
			clear_buffer();
			YYERROR;
		}

		emit("%s:\n", current_epilogue);
		emit("\tleave\n");
		emit("\tret\n");
		free(current_epilogue);
		current_epilogue = NULL;

		free(current_function);
		current_function = NULL;
	}
	;

parameter_list:
	IDENTIFIER
	{
		LOG("parameter_list -> IDENTIFIER (ID: %s)", $1);
		if (addVariable($1, current_function) == ERROR) {
			YYERROR;
		}

		set_variable_offset($1, current_function, param_offset);
		param_offset += 4;
	}
	| parameter_list ',' IDENTIFIER
	{
		LOG("parameter_list -> parameter_list ',' IDENTIFIER (ID: %s)", $3);
		if (addVariable($3, current_function) == ERROR) {
			YYERROR;
		}
		set_variable_offset($3, current_function, param_offset);
		param_offset += 4;
	}
	;

block:
	'{' block_item_list '}'
	{
		LOG("block -> { block_item_list }");
	}
	;

block_item_list:
	%empty
	{
		LOG("block_item_list -> empty");
	}
	| block_item_list declaration
	{
		LOG("block_item_list -> block_item_list declaration");
	}
	| block_item_list statement
	{
		LOG("block_item_list -> block_item_list statement");
	}
	;

declaration:
	AUTO identifier_list ';'
	{
		LOG("declaration -> AUTO identifier_list ';'");
	}
	| EXTRN extern_list ';'
	{
		LOG("declaration -> EXTRN extern_list ';'");
	}
	| AUTO IDENTIFIER '=' expression ';'
	{
		LOG("declaration -> AUTO IDENTIFIER '=' expression ';' (ID: %s)", $2);
		local_offset -= 4;
		emit("\tsub esp, 4\n");
		if (addVariable($2, current_function) == ERROR) {
			YYERROR;
		}
		set_variable_offset($2, current_function, local_offset);
		emit("\tmov DWORD PTR [ebp%+d], eax\n", local_offset);
	}
	;

identifier_list:
	IDENTIFIER
	{
		LOG("identifier_list -> IDENTIFIER (ID: %s)", $1);
		local_offset -= 4;
		emit("\tsub esp, 4\n");
		if (addVariable($1, current_function) == ERROR) {
			YYERROR;
		}
		set_variable_offset($1, current_function, local_offset);
	}
	| IDENTIFIER '[' expression ']'
	{
		LOG("identifier_list -> IDENTIFIER '[' expression ']' (ID: %s)", $1);
		local_offset -= 4;
		/* Reserve slot for the array base pointer. */
		emit("\tsub esp, 4\n");

		emit("\tmov ebx, eax\n");
		emit("\tshl ebx, 2\n");
		emit("\tsub esp, ebx\n");
		emit("\tlea ecx, [esp]\n");
		emit("\tmov [ebp%+d], ecx\n", local_offset);

		if (addVariable($1, current_function) == ERROR) {
			YYERROR;
		}
		set_variable_offset($1, current_function, local_offset);
		set_variable_array($1, current_function);
	}
	| identifier_list ',' IDENTIFIER
	{
		LOG("identifier_list -> identifier_list ',' IDENTIFIER (ID: %s)", $3);
		local_offset -= 4;
		emit("\tsub esp, 4\n");
		if (addVariable($3, current_function) == ERROR) {
			YYERROR;
		}
		set_variable_offset($3, current_function, local_offset);
	}
	| identifier_list ',' IDENTIFIER '[' expression ']'
	{
		LOG("identifier_list -> identifier_list ',' IDENTIFIER '[' expression ']' (ID: %s)", $3);
		local_offset -= 4;
		/* Reserve slot for the array base pointer. */
		emit("\tsub esp, 4\n");

		emit("\tmov ebx, eax\n");
		emit("\tshl ebx, 2\n");
		emit("\tsub esp, ebx\n");
		emit("\tlea ecx, [esp]\n");
		emit("\tmov [ebp%+d], ecx\n", local_offset);

		if (addVariable($3, current_function) == ERROR) {
			YYERROR;
		}
		set_variable_offset($3, current_function, local_offset);
		set_variable_array($3, current_function);
	}
	;

statement:
	if_sttmt
	{
		LOG("statement -> if_sttmt");
	}
	| while_sttmt
	{
		LOG("statement -> while_sttmt");
	}
	| for_sttmt
	{
		LOG("statement -> for_sttmt");
	}
	| break_sttmt
	{
		LOG("statement -> break_sttmt");
	}
	| continue_sttmt
	{
		LOG("statement -> continue_sttmt");
	}
	| return__sttmt
	{
		LOG("statement -> return__sttmt");
	}
	| block
	{
		LOG("statement -> block");
	}
	| expression_sttmt
	{
		LOG("statement -> expression_sttmt");
	}
	;

expression_sttmt:
	assignment_expression ';'
	{
		LOG("expression_sttmt -> expression ';'");
	}
	;

if_prefix:
	IF '('
	{
		if (if_depth >= IF_LABEL_STACK_DEPTH) {
			yyerror("if nesting too deep");
			YYERROR;
		}
		if_else_stack[if_depth] = new_label(".L");
		if_end_stack[if_depth] = new_label(".L");
		if_depth++;
	}
	;

if_condition:
	%empty
	{
		emit("\tcmp eax, 0\n");
		emit("\tje %s\n", if_else_stack[if_depth - 1]);
	}
	;

else_prefix:
	ELSE
	{
		emit("\tjmp %s\n", if_end_stack[if_depth - 1]);
		emit("%s:\n", if_else_stack[if_depth - 1]);
	}
	;

if_sttmt:
	if_prefix expression ')' if_condition statement  %prec IFX
	{
		LOG("if_sttmt -> IF '(' expression ')' statement (sin else)");
		emit("%s:\n", if_else_stack[if_depth - 1]);
		pop_if_labels();
	}
	| if_prefix expression ')' if_condition statement else_prefix statement
	{
		LOG("if_sttmt -> IF '(' expression ')' statement ELSE statement");
		emit("%s:\n", if_end_stack[if_depth - 1]);
		pop_if_labels();
	}
	;

while_prefix:
	WHILE '('
	{
		if (loop_depth >= LOOP_LABEL_STACK_DEPTH) {
			yyerror("while nesting too deep");
			YYERROR;
		}
		loop_start_stack[loop_depth] = new_label(".L");
		loop_end_stack[loop_depth] = new_label(".L");
		loop_continue_stack[loop_depth] = loop_start_stack[loop_depth];
		loop_body_stack[loop_depth] = NULL;
		emit("%s:\n", loop_start_stack[loop_depth]);
		loop_depth++;
	}
	expression ')'
	{
		emit("\tcmp eax, 0\n");
		emit("\tje %s\n", loop_end_stack[loop_depth - 1]);
	}
	;

while_sttmt:
	while_prefix statement
	{
		LOG("while_sttmt -> WHILE '(' expression ')' statement");
		emit("\tjmp %s\n", loop_start_stack[loop_depth - 1]);
		emit("%s:\n", loop_end_stack[loop_depth - 1]);
		pop_loop_labels();
	}
	;

for_sttmt:
	FOR '(' expression_opt ';'
	{
		if (loop_depth >= LOOP_LABEL_STACK_DEPTH) {
			yyerror("for nesting too deep");
			YYERROR;
		}
		loop_start_stack[loop_depth] = new_label(".L");
		loop_end_stack[loop_depth] = new_label(".L");
		loop_continue_stack[loop_depth] = new_label(".L");
		loop_body_stack[loop_depth] = new_label(".L");
		emit("%s:\n", loop_start_stack[loop_depth]);
		loop_depth++;
	}
	expression_opt ';'
	{
		if ($6) {
			emit("\tcmp eax, 0\n");
			emit("\tje %s\n", loop_end_stack[loop_depth - 1]);
		}
		emit("\tjmp %s\n", loop_body_stack[loop_depth - 1]);
		emit("%s:\n", loop_continue_stack[loop_depth - 1]);
	}
	expression_opt ')'
	{
		emit("\tjmp %s\n", loop_start_stack[loop_depth - 1]);
		emit("%s:\n", loop_body_stack[loop_depth - 1]);
	}
	statement
	{
		LOG("for_sttmt -> FOR '(' expression_opt ';' expression_opt ';' expression_opt ')' statement");
		emit("\tjmp %s\n", loop_continue_stack[loop_depth - 1]);
		emit("%s:\n", loop_end_stack[loop_depth - 1]);
		pop_loop_labels();
	}
	;

break_sttmt:
	BREAK ';'
	{
		LOG("break_sttmt -> BREAK ';'");
		if (loop_depth == 0) {
			yyerror("break outside loop");
			YYERROR;
		}
		emit("\tjmp %s\n", loop_end_stack[loop_depth - 1]);
	}
	;

continue_sttmt:
	CONTINUE ';'
	{
		LOG("continue_sttmt -> CONTINUE ';'");
		if (loop_depth == 0) {
			yyerror("continue outside loop");
			YYERROR;
		}
		emit("\tjmp %s\n", loop_continue_stack[loop_depth - 1]);
	}
	;

return__sttmt:
	RETURN '(' expression ')' ';'
	{
		LOG("return__sttmt -> RETURN '(' expression ')' ';'");
		emit("\tjmp %s\n", current_epilogue);
	}
	| RETURN ';'
	{
		/* Return without value leaves eax unchanged. */
		emit("\tjmp %s\n", current_epilogue);
	}
	;

expression:
	assignment_expression
	{
		LOG("expression -> assignment_expression");
	}
	;

expression_opt:
	%empty
	{
		$$ = 0;
	}
	| expression
	{
		$$ = 1;
	}
	;

lvalue:
	IDENTIFIER
	{
		LOG("lvalue -> IDENTIFIER (ID: %s)", $1);
		int offset = get_variable_offset($1, current_function);
		if (offset == -1) {
			if (!variableExists($1, NULL)) {
				fprintf(stderr, "Error: Variable '%s' not declared\n", $1);
				YYERROR;
			}
			emit("\tlea eax, %s\n", $1);
		} else {
			emit("\tlea eax, [ebp%+d]\n", offset);
		}
	}
	| IDENTIFIER '[' expression ']'
	{
		LOG("lvalue -> IDENTIFIER '[' expression ']' (ID: %s)", $1);
		int offset = get_variable_offset($1, current_function);
		if (offset == -1) {
			if (!variableExists($1, NULL)) {
				fprintf(stderr, "Error: Array '%s' not declared\n", $1);
				YYERROR;
			}
			emit("\tlea ebx, %s\n", $1);
		} else {
			emit("\tmov ebx, DWORD PTR [ebp%+d]\n", offset);
		}
		emit("\tshl eax, 2\n");
		emit("\tadd ebx, eax\n");
		emit("\tmov eax, ebx\n");
	}
	;

assignment_expression:
	logical_or_expression
	{
		LOG("assignment_expression -> logical_or_expression");
	}
	| lvalue '=' {
		emit("\tmov edi, eax\n");
		emit("\tpush edi\n");
	} assignment_expression
	{
		LOG("assignment_expression -> lvalue '=' assignment_expression");
		emit("\tpop edi\n");
		emit("\tmov DWORD PTR [edi], eax\n");
	}
	| lvalue compound_operator {
		emit("\tmov edi, eax\n");
		emit("\tpush edi\n");
	} assignment_expression
	{
		LOG("assignment_expression -> lvalue compound_operator assignment_expression");
		emit("\tpop edi\n");
		emit_compound_op($2);
	}
	| indexed_primary '=' {
		emit("\tmov edi, eax\n");
		emit("\tpush edi\n");
	} assignment_expression
	{
		LOG("assignment_expression -> indexed_primary '=' assignment_expression");
		emit("\tpop edi\n");
		emit("\tmov DWORD PTR [edi], eax\n");
	}
	| indexed_primary compound_operator {
		emit("\tmov edi, eax\n");
		emit("\tpush edi\n");
	} assignment_expression
	{
		LOG("assignment_expression -> indexed_primary compound_operator assignment_expression");
		emit("\tpop edi\n");
		emit_compound_op($2);
	}
	;

compound_operator:
	ADD_ASSIGN { $$ = COMPOUND_ADD; }
	| OLD_ADD_ASSIGN { $$ = COMPOUND_ADD; }
	| SUB_ASSIGN { $$ = COMPOUND_SUB; }
	| OLD_SUB_ASSIGN { $$ = COMPOUND_SUB; }
	| MUL_ASSIGN { $$ = COMPOUND_MUL; }
	| OLD_MUL_ASSIGN { $$ = COMPOUND_MUL; }
	| DIV_ASSIGN { $$ = COMPOUND_DIV; }
	| OLD_DIV_ASSIGN { $$ = COMPOUND_DIV; }
	| MOD_ASSIGN { $$ = COMPOUND_MOD; }
	| OLD_MOD_ASSIGN { $$ = COMPOUND_MOD; }
	| AND_ASSIGN { $$ = COMPOUND_AND; }
	| OLD_AND_ASSIGN { $$ = COMPOUND_AND; }
	| OR_ASSIGN { $$ = COMPOUND_OR; }
	| OLD_OR_ASSIGN { $$ = COMPOUND_OR; }
	| XOR_ASSIGN { $$ = COMPOUND_XOR; }
	| OLD_XOR_ASSIGN { $$ = COMPOUND_XOR; }
	| SHL_ASSIGN { $$ = COMPOUND_SHL; }
	| OLD_SHL_ASSIGN { $$ = COMPOUND_SHL; }
	| SHR_ASSIGN { $$ = COMPOUND_SHR; }
	| OLD_SHR_ASSIGN { $$ = COMPOUND_SHR; }
	;

logical_or_expression:
	logical_and_expression
	{
		LOG("logical_or_expression -> logical_and_expression");
	}
	| logical_or_expression OR { emit("\tpush eax\n"); } logical_and_expression
	{
		LOG("logical_or_expression -> logical_or_expression OR logical_and_expression");
		emit("\tpop ebx\n");
		emit("\tor eax, ebx\n");
		emit("\tcmp eax, 0\n");
		emit("\tsetne al\n");
		emit("\tmovzx eax, al\n");
	}
	;

logical_and_expression:
	equality_expression
	{
		LOG("logical_and_expression -> equality_expression");
	}
	| logical_and_expression AND { emit("\tpush eax\n"); } equality_expression
	{
		LOG("logical_and_expression -> logical_and_expression AND equality_expression");
		emit("\tpop ebx\n");
		emit("\tand eax, ebx\n");
		emit("\tcmp eax, 0\n");
		emit("\tsetne al\n");
		emit("\tmovzx eax, al\n");
	}
	;

equality_expression:
	relational_expression
	{
		LOG("equality_expression -> relational_expression");
	}
	| equality_expression EQ { emit("\tpush eax\n"); } relational_expression
	{
		LOG("equality_expression -> equality_expression EQ relational_expression");
		emit("\tpop ebx\n");
		emit("\tcmp ebx, eax\n");
		emit("\tsete al\n");
		emit("\tmovzx eax, al\n");
	}
	| equality_expression NE { emit("\tpush eax\n"); } relational_expression
	{
		LOG("equality_expression -> equality_expression NE relational_expression");
		emit("\tpop ebx\n");
		emit("\tcmp ebx, eax\n");
		emit("\tsetne al\n");
		emit("\tmovzx eax, al\n");
	}
	;

relational_expression:
	additive_expression
	{
		LOG("relational_expression -> additive_expression");
	}
	| relational_expression '<' { emit("\tpush eax\n"); } additive_expression
	{
		LOG("relational_expression -> relational_expression '<' additive_expression");
		emit("\tpop ebx\n");
		emit("\tcmp ebx, eax\n");
		emit("\tsetl al\n");
		emit("\tmovzx eax, al\n");
	}
	| relational_expression '>' { emit("\tpush eax\n"); } additive_expression
	{
		LOG("relational_expression -> relational_expression '>' additive_expression");
		emit("\tpop ebx\n");
		emit("\tcmp ebx, eax\n");
		emit("\tsetg al\n");
		emit("\tmovzx eax, al\n");
	}
	| relational_expression LE { emit("\tpush eax\n"); } additive_expression
	{
		LOG("relational_expression -> relational_expression LE additive_expression");
		emit("\tpop ebx\n");
		emit("\tcmp ebx, eax\n");
		emit("\tsetle al\n");
		emit("\tmovzx eax, al\n");
	}
	| relational_expression GE { emit("\tpush eax\n"); } additive_expression
	{
		LOG("relational_expression -> relational_expression GE additive_expression");
		emit("\tpop ebx\n");
		emit("\tcmp ebx, eax\n");
		emit("\tsetge al\n");
		emit("\tmovzx eax, al\n");
	}
	;

additive_expression:
	multiplicative_expression
	{
		LOG("additive_expression -> multiplicative_expression");
	}
	| additive_expression '+' { emit("\tpush eax\n"); } multiplicative_expression
	{
		LOG("additive_expression -> additive_expression '+' multiplicative_expression");
		emit("\tpop ebx\n");
		emit("\tadd eax, ebx\n");
	}
	| additive_expression '-' { emit("\tpush eax\n"); } multiplicative_expression
	{
		LOG("additive_expression -> additive_expression '-' multiplicative_expression");
		emit("\tpop ebx\n");
		emit("\tsub ebx, eax\n");
		emit("\tmov eax, ebx\n");
	}
		| additive_expression '&' { emit("\tpush eax\n"); } multiplicative_expression
	{
		LOG("additive_expression -> additive_expression '&' multiplicative_expression");
		emit("\tpop ebx\n");
		emit("\tand eax, ebx\n");
	}
	| additive_expression '|' { emit("\tpush eax\n"); } multiplicative_expression
	{
		LOG("additive_expression -> additive_expression '|' multiplicative_expression");
		emit("\tpop ebx\n");
		emit("\tor eax, ebx\n");
	}
	| additive_expression '^' { emit("\tpush eax\n"); } multiplicative_expression
	{
		LOG("additive_expression -> additive_expression '^' multiplicative_expression");
		emit("\tpop ebx\n");
		emit("\txor eax, ebx\n");
	}
	| additive_expression LSHIFT { emit("\tpush eax\n"); } multiplicative_expression
	{
		LOG("additive_expression -> additive_expression LSHIFT multiplicative_expression");
		emit("\tmov ecx, eax\n");
		emit("\tpop eax\n");
		emit("\tshl eax, cl\n");
	}
	| additive_expression RSHIFT { emit("\tpush eax\n"); } multiplicative_expression
	{
		LOG("additive_expression -> additive_expression RSHIFT multiplicative_expression");
		emit("\tmov ecx, eax\n");
		emit("\tpop eax\n");
		emit("\tshr eax, cl\n");
	}
	;

multiplicative_expression:
	unary_expression
	{
		LOG("multiplicative_expression -> unary_expression");
	}
	| multiplicative_expression '*' { emit("\tpush eax\n"); } unary_expression
	{
		LOG("multiplicative_expression -> multiplicative_expression '*' unary_expression");
		emit("\tpop ebx\n");
		emit("\timul eax, ebx\n");
	}
	| multiplicative_expression '/' { emit("\tpush eax\n"); } unary_expression
	{
		LOG("multiplicative_expression -> multiplicative_expression '/' unary_expression");
		emit("\tpop ebx\n");
		emit("\txchg eax, ebx\n");
		emit("\tmov edx, 0\n");
		emit("\tidiv ebx\n");
	}
	| multiplicative_expression '%' { emit("\tpush eax\n"); } unary_expression
	{
		LOG("multiplicative_expression -> multiplicative_expression '%%' unary_expression");
		emit("\tpop ebx\n");
		emit("\txchg eax, ebx\n");
		emit("\tmov edx, 0\n");
		emit("\tidiv ebx\n");
		emit("\tmov eax, edx\n");
	}
	;

unary_expression:
	'-' unary_expression %prec UMINUS
	{
		LOG("unary_expression -> '-' unary_expression (negación)");
		emit("\tneg eax\n");
	}
	| '!' unary_expression %prec '!'
	{
		LOG("unary_expression -> '!' unary_expression");
		emit("\tcmp eax, 0\n");
		emit("\tsete al\n");
		emit("\tmovzx eax, al\n");
	}
	| '&' lvalue %prec ADDR_OF
	{
		LOG("unary_expression -> '&' lvalue");
		/* The lvalue rule already leaves the address in EAX. */
	}
	| '*' unary_expression %prec DEREF
	{
		LOG("unary_expression -> '*' unary_expression");
		emit("\tmov eax, DWORD PTR [eax]\n");
	}
	| primary_expression
	{
		LOG("unary_expression -> primary_expression");
	}
	| INC lvalue
	{
		LOG("unary_expression -> INC lvalue (pre-increment)");
		emit("\tmov ebx, eax\n");
		emit("\tmov eax, DWORD PTR [ebx]\n");
		emit("\tinc eax\n");
		emit("\tmov DWORD PTR [ebx], eax\n");
	}
	| DEC lvalue
	{
		LOG("unary_expression -> DEC lvalue (pre-decrement)");
		emit("\tmov ebx, eax\n");
		emit("\tmov eax, DWORD PTR [ebx]\n");
		emit("\tdec eax\n");
		emit("\tmov DWORD PTR [ebx], eax\n");
	}
	| lvalue INC
	{
		LOG("unary_expression -> lvalue INC (post-increment)");
		emit("\tmov ebx, eax\n");
		emit("\tmov eax, DWORD PTR [ebx]\n");
		emit("\tmov ecx, eax\n");
		emit("\tinc ecx\n");
		emit("\tmov DWORD PTR [ebx], ecx\n");
	}
	| lvalue DEC
	{
		LOG("unary_expression -> lvalue DEC (post-decrement)");
		emit("\tmov ebx, eax\n");
		emit("\tmov eax, DWORD PTR [ebx]\n");
		emit("\tmov ecx, eax\n");
		emit("\tdec ecx\n");
		emit("\tmov DWORD PTR [ebx], ecx\n");
	}
	;

primary_expression:
	NUMBER
	{
		LOG("primary_expression -> NUMBER (valor: %d)", $1);
		emit("\tmov eax, %d\n", $1);
	}
	| IDENTIFIER
	{
		LOG("primary_expression -> IDENTIFIER (nombre: %s)", $1);
		int offset = get_variable_offset($1, current_function);
		if (offset == -1) {
			if (variableExists($1, NULL)) {
				/* Global arrays are already addresses. */
				emit("\tlea eax, %s\n", $1);
				if (!is_array_variable($1, NULL))
					emit("\tmov eax, [eax]\n");
			} else if (functionExists($1)) {
				/* Load function address as a value. */
				emit("\tlea eax, %s\n", $1);
			} else {
				fprintf(stderr, "Error: Variable '%s' not declared\n", $1);
				YYERROR;
			}
		} else {
			emit("\tmov eax, DWORD PTR [ebp%+d]\n", offset);
		}
	}
	| STRING
	{
		LOG("primary_expression -> STRING (valor: %s)", $1);
		char *label = new_label_str(".LC");
		emit(".section .rodata\n");
		emit("\t.long %s + 4\n", label);
		emit("%s:\n", label);
		emit("\t.string %s\n", $1);
		emit(".text\n");
		emit("\tlea eax, %s\n", label);
		free(label);

	}
	| '(' expression ')'
	{
		LOG("primary_expression -> '(' expression ')'");
	}
	| indexed_primary
	{
		LOG("primary_expression -> indexed_primary");
		emit("\tmov eax, DWORD PTR [eax]\n");
	}
	| INDIRECT_CALL '('
	{
		int offset = get_variable_offset($1, current_function);

		if (call_depth >= CALL_STACK_DEPTH) {
			yyerror("call nesting too deep");
			YYERROR;
		}
		arg_count_stack[call_depth++] = arg_count;
		arg_count = 0;
		/* Load function pointer value for indirect call. */
		if (offset != -1)
			emit("\tmov eax, DWORD PTR [ebp%+d]\n", offset);
		else if (variableExists($1, NULL))
			emit("\tlea eax, %s\n\tmov eax, [eax]\n", $1);
		else
			emit("\tlea eax, %s\n", $1);
		emit("\tpush eax\n");
		free($1);
	}
	argument_list ')'
	{
		int i;

		/* Call through function pointer expression. */
		for (i = 0; i < arg_count / 2; i++) {
			emit("\tmov ebx, DWORD PTR [esp+%d]\n", i * 4);
			emit("\tmov ecx, DWORD PTR [esp+%d]\n", (arg_count - 1 - i) * 4);
			emit("\tmov DWORD PTR [esp+%d], ecx\n", i * 4);
			emit("\tmov DWORD PTR [esp+%d], ebx\n", (arg_count - 1 - i) * 4);
		}
		emit("\tmov eax, DWORD PTR [esp+%d]\n", arg_count * 4);
		emit("\tmov eax, DWORD PTR [eax]\n");
		emit("\tcall eax\n");
		emit("\tadd esp, %d\n", (arg_count + 1) * 4);
		arg_count = arg_count_stack[--call_depth];
	}
	| IDENTIFIER '[' expression ']'
	{
		LOG("primary_expression -> IDENTIFIER '[' expression ']' (ID: %s)", $1);
		int offset = get_variable_offset($1, current_function);
		if (offset == -1) {
			if (!variableExists($1, NULL)) {
				fprintf(stderr, "Error: Array '%s' not declared\n", $1);
				YYERROR;
			}
			emit("\tlea ebx, %s\n", $1);
		} else {
			emit("\tmov ebx, DWORD PTR [ebp%+d]\n", offset);
		}
		emit("\tshl eax, 2\n");
		emit("\tadd ebx, eax\n");
		emit("\tmov eax, DWORD PTR [ebx]\n");
	}
	| IDENTIFIER '('
	{
		int offset = get_variable_offset($1, current_function);

		if (call_depth >= CALL_STACK_DEPTH) {
			yyerror("call nesting too deep");
			YYERROR;
		}
		arg_count_stack[call_depth++] = arg_count;
		arg_count = 0;
		/* Push callee descriptor address before arguments. */
		if (offset != -1)
			emit("\tmov eax, DWORD PTR [ebp%+d]\n", offset);
		else
			emit("\tlea eax, %s\n", $1);
		emit("\tpush eax\n");
	}
	argument_list ')'
	{
		int i;
		LOG("primary_expression -> IDENTIFIER '(' argument_list ')' (función: %s)", $1);
		/* Reverse arguments in place, then call through descriptor. */
		for (i = 0; i < arg_count / 2; i++) {
			emit("\tmov ebx, DWORD PTR [esp+%d]\n", i * 4);
			emit("\tmov ecx, DWORD PTR [esp+%d]\n", (arg_count - 1 - i) * 4);
			emit("\tmov DWORD PTR [esp+%d], ecx\n", i * 4);
			emit("\tmov DWORD PTR [esp+%d], ebx\n", (arg_count - 1 - i) * 4);
		}
		emit("\tmov eax, DWORD PTR [esp+%d]\n", arg_count * 4);
		emit("\tmov eax, DWORD PTR [eax]\n");
		emit("\tcall eax\n");
		emit("\tadd esp, %d\n", (arg_count + 1) * 4);
		arg_count = arg_count_stack[--call_depth];
	}
	;

indexed_primary:
	'(' expression ')' '[' { emit("\tmov ebx, eax\n"); } expression ']'
	{
		LOG("indexed_primary -> '(' expression ')' '[' expression ']'");
		emit("\tshl eax, 2\n");
		emit("\tadd ebx, eax\n");
		emit("\tmov eax, ebx\n");
	}
	;

argument_list:
	%empty
	{
		LOG("argument_list -> empty");
		arg_count = 0;
	}
	| expression
	{
		LOG("argument_list -> expression");
		arg_count = 1;
		emit("\tpush eax\n");
	}
	| argument_list ',' expression
	{
		LOG("argument_list -> argument_list ',' expression");
		arg_count++;
		emit("\tpush eax\n");
	}
	;

%%

void yyerror(const char *s)
{
	fprintf(stderr, "Error: %s\n", s);
}

int yywrap(void)
{
	return 1;
}

int main(int ac, char **av)
{
	FILE *in = stdin;

	if (ac > 1 && strcmp(av[1], "-") != 0) {
		in = fopen(av[1], "r");
		if (!in) {
			fprintf(stderr, "Error: cannot open '%s'\n", av[1]);
			return 1;
		}
	}
	yyin = in;
	if (yyparse() != 0) {
		if (in != stdin)
			fclose(in);
		return 1;
	}
	if (in != stdin)
		fclose(in);
	return 0;
}
