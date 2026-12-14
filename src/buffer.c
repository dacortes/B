// SPDX-License-Identifier: GPL-2.0
#include <buffer.h>

static char *output_buffer;
static size_t output_size;

/**
 * @brief Appends a printf-formatted fragment to the global output buffer.
 *
 * Resizes the module-private output_buffer to fit @fmt's rendered output
 * (plus a trailing NUL), then writes the formatted text at the current
 * end of the buffer and advances output_size by the number of bytes
 * produced. The length is computed with a first vsnprintf(NULL, 0, ...)
 * pass, so the buffer grows by exactly what is needed and no static
 * upper bound is imposed on the fragment. Each call is a fresh va_start
 * pass; the fmt string is therefore interpreted twice, which is safe
 * for the standard specifiers used in the codegen but would diverge
 * under %n or locale-sensitive conversions.
 *
 * The function is fatal on allocation failure: it prints a short
 * diagnostic on stderr and calls exit(1), leaving the previous buffer
 * untouched (realloc preserves the old block on failure) so the process
 * teardown does not leak anything that is still reachable through
 * output_buffer. The return value of vsnprintf is not checked for a
 * negative encoding error; a negative value would underflow the size_t
 * cast and make the subsequent realloc request a huge block, which is
 * then rejected and routed to the same exit(1) path.
 *
 * Both output_buffer and output_size are module-private in practice;
 * callers must not read or write them directly. The buffer is not
 * NUL-terminated when the function returns (vsprintf does terminate the
 * current write, but a subsequent emit overwrites that NUL), so callers
 * that need a C string must add their own terminator after the last
 * emit or rely on the final flush helper.
 *
 * @param fmt printf-style format string describing the fragment to
 *            append. Trailing newlines, if wanted, must be included by
 *            the caller.
 * @param ... Variadic arguments consumed by @fmt.
 */
void emit(const char *fmt, ...)
{
	va_list args;

	va_start(args, fmt);
	size_t len = vsnprintf(NULL, 0, fmt, args);

	va_end(args);

	char *new_buffer = realloc(output_buffer, output_size + len + 1);

	if (!new_buffer) {
		fprintf(stderr, "Error: memory allocation failed\n");
		exit(1);
	}
	output_buffer = new_buffer;

	va_start(args, fmt);
	vsprintf(output_buffer + output_size, fmt, args);
	va_end(args);
	output_size += len;
}

/**
 * @brief Writes the accumulated output buffer to stdout.
 *
 * Emits exactly output_size bytes from output_buffer as a single
 * fwrite() call on stdout, with no extra newline and no NUL terminator
 * appended. This is a one-shot dump: the function does not clear
 * output_size, does not free output_buffer, and does not restore the
 * buffer to an empty state, so calling it twice would print the same
 * content twice. Callers that need to keep emitting after a flush must
 * reset the globals themselves (or wait for the process to exit, which
 * is the current usage).
 *
 * Returns silently when the buffer is NULL or empty, which makes the
 * call safe on a compiler run that produced no output (e.g. a syntax
 * error before codegen). The return value of fwrite() is not checked:
 * if stdout is closed or a pipe reader disappears, the bytes are lost
 * without any diagnostic, and any pending error only shows up later via
 * the exit status. For the compiler's use case (write the whole .s to
 * a file or pipe and exit) this is acceptable, but a streaming caller
 * would want the return value and a short-write loop.
 *
 * Note that stdout is left unflushed here: buffering is only forced by
 * exit() at the end of the process. If the caller mixes this with
 * fprintf(stderr, ...) diagnostics, ordering between stdout and stderr
 * is not guaranteed without an explicit fflush(stdout) or setvbuf.
 */
void flush_output(void)
{
	if (!output_buffer || output_size == 0)
		return;

	fwrite(output_buffer, 1, output_size, stdout);
}

/**
 * @brief Releases the accumulated output buffer and resets its size.
 *
 * Frees output_buffer when non-NULL and resets output_size to 0 so that
 * a subsequent emit() starts from an empty buffer. When output_buffer
 * is already NULL the function is a no-op, which makes it safe to call
 * from cleanup paths that may or may not have produced any output (for
 * example after an early parse error). The reset is atomic in the sense
 * that both the pointer and the size are updated together: no caller
 * can observe a state where output_buffer is freed but output_size is
 * still non-zero.
 *
 * Note that the function does not flush: any bytes still buffered are
 * discarded, not written to stdout. Callers that want the output on
 * screen or in a pipe must call flush_output() first. After this call
 * the compiler can keep using emit() again: the next emit will allocate
 * a fresh buffer of the appropriate size, so this routine is suitable
 * as a per-compilation reset in a multi-run process as well as a
 * teardown helper at exit.
 */
void clear_buffer(void)
{
	if (output_buffer) {
		free(output_buffer);
		output_buffer = NULL;
		output_size = 0;
	}
}
