// SPDX-License-Identifier: GPL-2.0
#include "cases.h"

#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define MAX_CASES 256
#define MAX_PATH 512
#define CMD_BUF 2048

/**
 * cmp_name - compare two string pointers for qsort
 * @a: first element
 * @b: second element
 *
 * Return: strcmp result of the pointed strings
 */
static int cmp_name(const void *a, const void *b)
{
	const char *const *pa = a;
	const char *const *pb = b;

	return strcmp(*pa, *pb);
}

/**
 * decode_stdout - copy a quoted expectation and expand simple escapes
 * @src: first character after the opening quote
 * @len: number of bytes up to the closing quote
 *
 * Return: allocated decoded string, or NULL on allocation failure
 */
static char *decode_stdout(const char *src, size_t len)
{
	char *dst = malloc(len + 1);
	size_t i;
	size_t j = 0;

	if (!dst)
		return NULL;
	for (i = 0; i < len; i++) {
		if (src[i] == '\\' && i + 1 < len) {
			i++;
			if (src[i] == 'n')
				dst[j++] = '\n';
			else if (src[i] == 't')
				dst[j++] = '\t';
			else
				dst[j++] = src[i];
		} else {
			dst[j++] = src[i];
		}
	}
	dst[j] = '\0';
	return dst;
}

/**
 * parse_meta - parse expected exit or compile error from a .b file
 * @path: path to the .b file
 * @expect_exit: output expected exit code
 * @expect_compile_err: output flag for expected compile error
 * @expect_stdout: output allocated expected stdout, or NULL
 *
 * Return: 0 on success, -1 on parse failure
 */
static int parse_meta(const char *path, int *expect_exit,
		      int *expect_compile_err, char **expect_stdout)
{
	FILE *fp;
	char line[1024];

	*expect_exit = 0;
	*expect_compile_err = 0;
	*expect_stdout = NULL;
	fp = fopen(path, "r");
	if (!fp)
		return -1;
	if (!fgets(line, sizeof(line), fp)) {
		fclose(fp);
		return -1;
	}
	fclose(fp);
	if (strstr(line, "expected_compile_error=1")) {
		*expect_compile_err = 1;
		return 0;
	}
	{
		char *p = strstr(line, "expected_exit=");

		if (!p)
			return -1;
		*expect_exit = atoi(p + strlen("expected_exit="));
	}
	{
		char *p = strstr(line, "expected_stdout=\"");
		char *end;

		if (!p)
			return 0;
		p += strlen("expected_stdout=\"");
		end = strchr(p, '"');
		if (!end)
			return -1;
		*expect_stdout = decode_stdout(p, end - p);
		if (!*expect_stdout)
			return -1;
	}
	return 0;
}

/**
 * run_cmd - execute a shell command and return exit status
 * @cmd: command string
 *
 * Return: process exit code, or -1 on failure
 */
static int run_cmd(const char *cmd)
{
	int st = system(cmd);

	if (st == -1)
		return -1;
	if (WIFEXITED(st))
		return WEXITSTATUS(st);
	return -1;
}

/**
 * run_one - compile, link and run a single .b test case
 * @path: path to the .b file
 * @compiler: path to compiler binary
 * @brt0: path to brt0 object
 * @name: display name
 *
 * Return: 0 on pass, 1 on fail
 */
static int run_one(const char *path, const char *compiler, const char *brt0,
		   const char *name)
{
	int expect_exit = 0;
	int expect_compile_err = 0;
	char *expect_stdout = NULL;
	char cmd[CMD_BUF];
	int rc;
	int failed = 1;

	if (parse_meta(path, &expect_exit, &expect_compile_err,
		       &expect_stdout) != 0) {
		fprintf(stdout, "%s %s: invalid metadata\n", STR_FAIL, name);
		return 1;
	}

	snprintf(cmd, sizeof(cmd),
		 "timeout 10s %s < %s > /tmp/btest.s 2>/tmp/btest.err",
		 compiler, path);
	rc = run_cmd(cmd);
	if (expect_compile_err) {
		if (rc != 0) {
			printf("%s %s\n", STR_PASS, name);
			failed = 0;
		} else {
			fprintf(stdout, "%s %s: expected compile error, got exit 0\n", STR_FAIL, name);
		}
		goto out;
	}
	if (rc != 0) {
		fprintf(stdout, "%s %s: compiler exited %d\n", STR_FAIL, name, rc);
		goto out;
	}

	snprintf(cmd, sizeof(cmd),
		 "timeout 10s gcc -c -m32 -x assembler /tmp/btest.s -o /tmp/btest.o 2>/tmp/btest.gcc");
	rc = run_cmd(cmd);
	if (rc != 0) {
		fprintf(stdout, "%s %s: assembler failed (%d)\n", STR_FAIL, name, rc);
		goto out;
	}

	snprintf(cmd, sizeof(cmd),
		 "timeout 10s ld -m elf_i386 /tmp/btest.o %s -o /tmp/btest.bin 2>/tmp/btest.ld",
		 brt0);
	rc = run_cmd(cmd);
	if (rc != 0) {
		fprintf(stdout, "%s %s: linker failed (%d)\n", STR_FAIL, name, rc);
		goto out;
	}

	rc = run_cmd("timeout 10s /tmp/btest.bin > /tmp/btest.out 2>/tmp/btest.runerr");
	if (rc != expect_exit) {
		fprintf(stdout, "%s %s: expected exit %d, got %d\n", STR_FAIL, name, expect_exit, rc);
		goto out;
	}
	if (expect_stdout) {
		FILE *fp = fopen("/tmp/btest.out", "rb");
		char output[4096];
		size_t len = 0;

		if (fp) {
			len = fread(output, 1, sizeof(output) - 1, fp);
			fclose(fp);
		}
		output[len] = '\0';
		if (strcmp(output, expect_stdout) != 0) {
			fprintf(stdout, "%s %s: stdout mismatch\n", STR_FAIL, name);
			goto out;
		}
	}
	printf("%s %s\n", STR_PASS, name);
	failed = 0;
out:
	free(expect_stdout);
	return failed;
}

int run_b_cases(const char *dir, const char *compiler, const char *brt0)
{
	DIR *d;
	struct dirent *ent;
	char *names[MAX_CASES];
	int count = 0;
	int fails = 0;
	int i;

	d = opendir(dir);
	if (!d) {
		fprintf(stderr, "Error: cannot open cases dir: %s\n", dir);
		return 1;
	}
	while ((ent = readdir(d)) != NULL && count < MAX_CASES) {
		size_t len = strlen(ent->d_name);

		if (len > 2 && strcmp(ent->d_name + len - 2, ".b") == 0) {
			names[count] = strdup(ent->d_name);
			if (names[count])
				count++;
		}
	}
	closedir(d);
	qsort(names, count, sizeof(char *), cmp_name);

	printf("== B source cases ==\n");
	for (i = 0; i < count; i++) {
		char path[MAX_PATH];

		snprintf(path, sizeof(path), "%s/%s", dir, names[i]);
		fails += run_one(path, compiler, brt0, names[i]);
		free(names[i]);
	}
	printf("[SUMMARY] total=%d passed=%d failed=%d\n",
	       count, count - fails, fails);
	return fails;
}
