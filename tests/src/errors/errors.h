/* SPDX-License-Identifier: GPL-2.0 */
/**
 * @file errors.h
 * @brief Error codes and diagnostics helpers for the B compiler.
 *
 * Centralizes the numeric exit codes used across the project and exposes
 * exitError(), the small helper that prints a diagnostic on stderr and
 * forwards an exit status to the caller. Keeping the codes here (rather
 * than sprinkling magic numbers) lets callers pick a stable value per
 * failure class and makes the exit codes observable from the shell
 * reproducible across runs.
 */
#ifndef ERRORS_H
#define ERRORS_H

#include <stdio.h>
#include <string.h>
#include <stdlib.h>

/**
 * @def ERROR
 * @brief Return code indicating an error condition.
 */
#define ERROR	-1

/**
 * @def true
 * @brief Boolean true value.
 */
#define true	1

/**
 * @def false
 * @brief Boolean false value.
 */
#define false	0

/**
 * @enum errors_e
 * @brief Stable exit codes for the compiler's failure classes.
 *
 * Values are kept small and non-zero so that they fit in a POSIX exit
 * status (0..255) and cannot be confused with a successful run. New
 * codes should be appended at the end of the enum to avoid renumbering
 * existing ones, since scripts and test runners may rely on the
 * concrete values.
 *
 * @var errors_e::err_param
 *   Invalid or missing command-line arguments (e.g. no source file
 *   supplied to the compiler).
 * @var errors_e::err_mem
 *   Allocation or internal-resource failure (calloc/realloc/strdup,
 *   inability to open a required file, and similar cases).
 */
enum errors_e {
	err_param = 1,
	err_mem,
};

typedef enum errors_e errors;

/**
 * @brief Prints an error diagnostic and returns the supplied code.
 *
 * Writes "Error: <str>" on stderr followed by a newline, then returns
 * @numErr unchanged so callers can write `exit(exitError(...))` or
 * `return exitError(...)` without a separate assignment. If @str is
 * NULL the message is skipped and ERROR is returned instead of
 * @numErr, so a missing message cannot silently turn into a different
 * exit status.
 *
 * The name is historical: the function does not call exit() and has
 * no side effect beyond the stderr write. Callers that want to abort
 * the process must wrap the call, e.g. `exit(exitError(err_mem, ...))`.
 * The returned value is not validated against any range; passing a
 * negative @numErr will be forwarded verbatim to the caller's exit().
 *
 * @param numErr Code to return to the caller on success of the
 *               message write. Typically one of the err_* constants.
 * @param str    Diagnostic message to print; must be NUL-terminated.
 *               NULL is tolerated and yields ERROR.
 * @return int   @numErr on success, ERROR (-1) when @str is NULL.
 */
int exitError(int numErr, char *str);
#endif
