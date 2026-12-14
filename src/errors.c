// SPDX-License-Identifier: GPL-2.0
#include <errors.h>

/**
 * @brief Reports an error message and returns the supplied code.
 *
 * Prints "Error: <str>" on stderr followed by a newline, then returns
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
 * @param numErr Code to return to the caller on success of the message
 *               write. Typically one of the err_* constants.
 * @param str    Diagnostic message to print; must be NUL-terminated.
 *               NULL is tolerated and yields ERROR.
 * @return int   @numErr on success, ERROR (-1) when @str is NULL.
 */
int exitError(int numErr, char *str)
{
	if (!str)
		return ERROR;

	fprintf(stderr, "Error: %s\n", str);
	return numErr;
}
