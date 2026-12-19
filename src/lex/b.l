%option noinput nounput
%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "y.tab.h"

static int parse_char(const char *s, int *consumed)
{
	unsigned char c = (unsigned char)s[0];
	int n = 1;

	if (c != '\\') {
		*consumed = 1;
		return c;
	}
	c = (unsigned char)s[1];
	if (c == 'n') { *consumed = 2; return '\n'; }
	if (c == 't') { *consumed = 2; return '\t'; }
	if (c == '0') { *consumed = 2; return '\0'; }
	if (c == '\\') { *consumed = 2; return '\\'; }
	if (c == '\'') { *consumed = 2; return '\''; }
	if (c == '"') { *consumed = 2; return '"'; }
	if (c == 'x') {
		int v = 0;

		n = 2;
		while ((s[n] >= '0' && s[n] <= '9') ||
		       (s[n] >= 'a' && s[n] <= 'f') ||
		       (s[n] >= 'A' && s[n] <= 'F')) {
			char h = s[n];
			int d;

			if (h >= '0' && h <= '9')
				d = h - '0';
			else if (h >= 'a' && h <= 'f')
				d = h - 'a' + 10;
			else
				d = h - 'A' + 10;
			v = (v * 16) + d;
			n++;
		}
		*consumed = n;
		return v;
	}
	if (c >= '0' && c <= '7') {
		int v = 0;
		int i = 1;

		while (i < 4 && s[i] >= '0' && s[i] <= '7') {
			v = (v * 8) + (s[i] - '0');
			i++;
		}
		*consumed = i;
		return v;
	}
	*consumed = 2;
	return c;
}
%}

%%
"auto"			{ return AUTO; }
"extrn"			{ return EXTRN; }
"if"			{ return IF; }
"else"			{ return ELSE; }
"while"			{ return WHILE; }
"for"			{ return FOR; }
"break"			{ return BREAK; }
"continue"		{ return CONTINUE; }
"return"		{ return RETURN; }

"++"			{ return INC; }
"--"			{ return DEC; }

"+="			{ return ADD_ASSIGN; }
"-="			{ return SUB_ASSIGN; }
"*="			{ return MUL_ASSIGN; }
"/="			{ return DIV_ASSIGN; }
"%="			{ return MOD_ASSIGN; }
"&="			{ return AND_ASSIGN; }
"|="			{ return OR_ASSIGN; }
"^="			{ return XOR_ASSIGN; }
"<<="			{ return SHL_ASSIGN; }
">>="			{ return SHR_ASSIGN; }
	/* Keep "= &x" and "= *x" available as plain assignments. */
"=+"/[ \t\n0-9]	{ return OLD_ADD_ASSIGN; }
"=-"/[ \t\n0-9]	{ return OLD_SUB_ASSIGN; }
"=*"/[ \t\n0-9]	{ return OLD_MUL_ASSIGN; }
"=/"/[ \t\n0-9]	{ return OLD_DIV_ASSIGN; }
"=%"/[ \t\n0-9]	{ return OLD_MOD_ASSIGN; }
"=&"/[ \t\n0-9]	{ return OLD_AND_ASSIGN; }
"=|"/[ \t\n0-9]	{ return OLD_OR_ASSIGN; }
"=^"/[ \t\n0-9]	{ return OLD_XOR_ASSIGN; }
"=<<"/[ \t\n0-9]	{ return OLD_SHL_ASSIGN; }
"=>>"/[ \t\n0-9]	{ return OLD_SHR_ASSIGN; }

[0-9]+ {
	yylval.num = (int)strtoul(yytext, NULL, 10);
	return NUMBER;
}

[a-zA-Z_][a-zA-Z0-9_]* {
	yylval.str = strdup(yytext);
	return IDENTIFIER;
}

\"([^\\\"]|\\.)*\" {
	yylval.str = strdup(yytext);
	return STRING;
}

	/* Match an indirect call prefix only when a call follows it. */
"(*"[a-zA-Z_][a-zA-Z0-9_]*")"/"(" {
	yylval.str = strdup(yytext + 2);
	yylval.str[strlen(yylval.str) - 1] = '\0';
	return INDIRECT_CALL;
}

\'([^\\\']|\\.)+\' {
	int consumed = 0;

	yylval.num = parse_char(yytext + 1, &consumed);
	return NUMBER;
}

"/*"([^*]|\*+[^*/])*\*+"/"		;

"=="			{ return EQ; }
"!="			{ return NE; }
"<="			{ return LE; }
">="			{ return GE; }
"&&"			{ return AND; }
"||"			{ return OR; }
"<<"			{ return LSHIFT; }
">>"			{ return RSHIFT; }
"^"				{ return '^'; }
"!"				{ return '!'; }
"+"				{ return '+'; }
"-"				{ return '-'; }
"*"				{ return '*'; }
"/"				{ return '/'; }
"%"				{ return '%'; }
"="				{ return '='; }
"<"				{ return '<'; }
">"				{ return '>'; }
"!"				{ return '!'; }
"&"				{ return '&'; }
"|"				{ return '|'; }
"("				{ return '('; }
")"				{ return ')'; }
"{"				{ return '{'; }
"}"				{ return '}'; }
"["				{ return '['; }
"]"				{ return ']'; }
";"				{ return ';'; }
","				{ return ','; }

[ \t\n]+		;
.				{ fprintf(stderr, "unknown character: %c\n", *yytext); }
%%