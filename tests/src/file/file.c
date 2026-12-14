// SPDX-License-Identifier: GPL-2.0
#include <file.h>

/**
 * @brief Verifies that a filename ends with the .b extension.
 *
 * Checks that @name is at least three characters long (so that
 * "<char>.b" fits) and that its last two characters are exactly ".b".
 * On mismatch, prints a diagnostic on stderr and returns ERROR; on
 * success, returns false (0). The return value is therefore not a
 * boolean in the usual sense: 0 means "extension is valid", while a
 * non-zero value (ERROR, -1) means "invalid or too short".
 *
 * @param name Filename to check; must be NUL-terminated.
 * @param size Length of @name in bytes, excluding the terminating NUL.
 * @return int 0 when the extension is valid, ERROR (-1) otherwise.
 */
int checkExtension(char *name, int size)
{
	if (size < 3) {
		fprintf(stderr,
			"Error: The file name must include its extension and a name consisting of at least one character.\n");
		return ERROR;
	}

	char *exten = &name[size - 2];

	if (strncmp(".b", exten, 2)) {
		fprintf(stderr, "Error: file extension %s\n", name);
		return ERROR;
	}
	return false;
}

/**
 * @brief Validates that a path is a readable file with a .b extension.
 *
 * Performs three checks in order: the extension via checkExtension()
 * (which rejects names shorter than three characters), existence via
 * access(F_OK), and read permission via access(R_OK). On the first
 * failure, prints a diagnostic on stderr and returns ERROR; if all
 * three pass, returns false (0). Like checkExtension(), the return
 * value is inverted relative to the usual "check" convention: 0 means
 * valid, non-zero means invalid.
 *
 * The function only inspects metadata; it does not open the file, so
 * the check is subject to the usual TOCTOU race if the caller relies
 * on it to guarantee the file will still be readable when it is later
 * fopen()ed. In a single-user compiler that is acceptable, but callers
 * that intend to open the file should treat the open() return value as
 * authoritative.
 *
 * @param name Path to the file to validate; must be NUL-terminated.
 * @param size Length of @name in bytes, excluding the terminating NUL.
 * @return int 0 when the file is valid and readable, ERROR (-1) otherwise.
 */
int checkFiles(char *name, int size)
{
	if (checkExtension(name, size))
		return ERROR;

	if (access(name, F_OK)) {
		fprintf(stderr, "Error: The file does not exist: %s.\n", name);
		return ERROR;
	}
	if (access(name, R_OK)) {
		fprintf(stderr, "Error: The file does not have read permission: %s.\n", name);
		return ERROR;
	}
	return false;
}

/**
 * @brief Releases the strings and the array owned by a file_t.
 *
 * Walks the NULL-terminated array at @self->files, free()ing each
 * string element and clearing its slot, then free()s the array
 * itself. Returns early without doing anything if @self->files is
 * NULL or if the array is empty (@self->files[0] is NULL). After a
 * successful call the caller must not dereference @self->files
 * again: the field still holds the dangling pointer, so either
 * reassign it to NULL immediately or treat the file_t as dead.
 *
 * @param self Pointer to the file_t whose files are being released.
 *             Must not be NULL.
 */
void clearFiles(file_t *self)
{
	if (!self->files || !*self->files)
		return;

	int i = 0;

	while (self->files[i]) {
		free(self->files[i]);
		self->files[i] = NULL;
		++i;
	}
	free(self->files);
}

/**
 * @brief Releases the resources held by a file_t without freeing it.
 *
 * Delegates the per-file string cleanup to @self->clearFiles(), then
 * free()s @self->buffer if non-NULL and clears the field so a later
 * call becomes a no-op for the buffer. The file_t itself is not
 * freed: the caller keeps ownership of @self and is responsible for
 * freeing it once the object is no longer needed.
 *
 * The method assumes @self was properly initialized (non-NULL and
 * with a valid clearFiles function pointer in place). Calling it on
 * a partially-constructed or already-destroyed object leads to
 * undefined behavior; the usual pattern is to guard the call site,
 * e.g. `if (f) clear(f); free(f);`.
 *
 * @param self Pointer to the file_t whose contents are being cleared.
 *             Must not be NULL and must hold a valid clearFiles method.
 */
void clear(file_t *self)
{
	self->clearFiles(self);
	if (self->buffer) {
		free(self->buffer);
		self->buffer = NULL;
	}
}

/**
 * @brief Ensures the buffer ends with a trailing newline.
 *
 * If the buffer already holds at least one byte and its last character
 * is not '\n', grows the buffer by two bytes (the '\n' plus the
 * terminating NUL), writes those two bytes, and bumps lenBuff by one
 * so the newline is accounted for. No-op when the buffer is empty or
 * already newline-terminated, so calling it repeatedly is safe.
 *
 * On realloc failure the function does not return: it releases the
 * partially-owned resources held by @self (the current line, if any),
 * closes @fp, and terminates the process with the code produced by
 * exitError(err_mem, ...). The @fp argument is therefore used only
 * along the failure path; the success path does not touch it. Callers
 * must pass a valid, still-open FILE * in order for that cleanup to
 * leave the process in a consistent state.
 *
 * @param self File wrapper whose buffer may need the trailing newline.
 *             Must not be NULL and must have been initialized.
 * @param fp   Open stream handed to the error path for cleanup; unused
 *             when the function succeeds.
 */
void newLine(file_t *self, FILE *fp)
{
	if (self->lenBuff > 0 && self->buffer[self->lenBuff - 1] != '\n') {
		char *new_buff = realloc(self->buffer, self->lenBuff + 2);

		if (!new_buff) {
			free(self->line);
			fclose(fp);
			exit(exitError(err_mem, "realloc failed"));
		}
		self->buffer = new_buff;
		self->buffer[self->lenBuff] = '\n';
		self->buffer[self->lenBuff + 1] = '\0';
		self->lenBuff += 1;
	}
}

/**
 * @brief Reads all lines from @fp and appends them to the buffer.
 *
 * Drains @fp line by line using getline(), growing self->buffer with
 * realloc() and memcpy()-ing each chunk into the tail; lenBuff tracks
 * the number of bytes currently stored. After the loop, newLine()
 * ensures the accumulated buffer ends with '\n' when it is non-empty,
 * then the scratch line buffer and the stream are released. The
 * function returns 0 on success; on realloc failure it releases the
 * scratch line, closes @fp and terminates the process via exit() with
 * the code returned by exitError(err_mem, ...), so there is no
 * recoverable error path in practice.
 *
 * The function always prints a short dump of the accumulated buffer
 * to stderr (length plus contents) before returning. That dump is a
 * development aid, not part of the public contract, and callers must
 * not rely on its format or presence; it also means this routine is
 * not suitable for silent batch processing without redirecting
 * stderr.
 *
 * @param self File wrapper whose buffer will be filled. Must not be
 *             NULL and must have been initialized.
 * @param fp   Open stream to read from. Ownership is transferred to
 *             this function: it is closed before return (and on the
 *             fatal error path).
 * @return int Always 0 in the current implementation; reserved for
 *             future use if the error path is converted from exit()
 *             to a return value.
 */
int addBuffer(file_t *self, FILE *fp)
{
	ssize_t nread;

	while ((nread = getline(&self->line, &self->lenLine, fp)) != -1) {
		size_t lenLine = (size_t)nread;

		char *new_buff = realloc(self->buffer, self->lenBuff + lenLine + 1);

		if (!new_buff) {
			free(self->line);
			fclose(fp);
			exit(exitError(err_mem, "realloc failed"));
		}
		self->buffer = new_buff;

		memcpy(self->buffer + self->lenBuff, self->line, lenLine);
		self->lenBuff += lenLine;
		self->buffer[self->lenBuff] = '\0';
	}
	newLine(self, fp);
	free(self->line);
	self->line = NULL;
	self->lenLine = 0;
	fclose(fp);

	if (self->buffer)
		fprintf(stderr, "Buffer acumulado (%lu bytes):\n%s\n",
				self->lenBuff, self->buffer);

	return 0;
}

/**
 * @brief Reads every file registered in @self->files into the buffer.
 *
 * Walks the NULL-terminated list at self->files, fopen()ing each entry
 * in read mode and handing the stream to addBuffer(), which appends
 * its contents to self->buffer and closes the stream on return. The
 * loop ends when the first NULL entry is reached, so the caller must
 * have terminated the list properly before calling this function.
 *
 * The function aborts the process on both error paths:
 *   - if @self->files is NULL or empty, it releases whatever strings
 *     remain via clearFiles() and exits with the code returned by
 *     exitError(err_mem, "Null pointer: files");
 *   - if fopen() fails for any entry, it releases the list and exits
 *     with exitError(err_mem, "Null pointer: fp"). The diagnostic
 *     message names a "null pointer" even though the actual failure is
 *     an open() error, which is misleading for end users; the real
 *     cause is only visible via errno in the surrounding code.
 *
 * @param self File wrapper whose files list will be read. Must not be
 *             NULL, must have been initialized with at least one path,
 *             and must hold valid addBuffer/clearFiles function pointers.
 * @return int Always 0 in the current implementation; reserved for
 *             future use if the error paths are converted from exit()
 *             to return values.
 */
int readFiles(file_t *self)
{
	if (!self->files || !*self->files) {
		self->clearFiles(self);
		exit(exitError(err_mem, "Null pointer: files"));
	}
	int		i = 0;

	while (self->files[i]) {
		FILE *fp = fopen(self->files[i], "r");

		if (!fp) {
			self->clearFiles(self);
			exit(exitError(err_mem, "Null pointer: fp"));
		}
		self->addBuffer(self, fp);
		++i;
	}
	return 0;
}

/**
 * @brief Initializes a file_t instance with default field values.
 *
 * Zeroes the pointer and length fields (files, buffer, line, lenLine,
 * lenBuff) and binds the file_t's method pointers (clearFiles,
 * readFiles, addBuffer, clear) to the implementations in this module.
 * Together these assignments put @self into the "empty, ready to use"
 * state that readFiles() expects. The function does not allocate any
 * memory: @self must already be a valid, caller-owned storage slot
 * (stack or heap) large enough to hold the struct.
 *
 * Because the method pointers are set here rather than in the header,
 * a file_t that is zero-initialized by hand (or reused after clear())
 * will not have them populated, and calling clear() / readFiles() /
 * addBuffer() on such an object will jump through a NULL pointer.
 * Callers are expected to run setFile() once before any other method,
 * and only once per instance unless the previous contents have already
 * been released with clear() (otherwise the old pointers are leaked).
 *
 * @param self Pointer to the file_t instance being initialized. Must
 *             not be NULL and must point to caller-owned storage.
 */
void setFile(file_t *self)
{
	self->files = NULL;
	self->buffer = NULL;
	self->line = NULL;

	self->lenLine = 0;
	self->lenBuff = 0;
	self->clearFiles = clearFiles;
	self->readFiles = readFiles;
	self->addBuffer = addBuffer;
	self->clear = clear;
}

/**
 * @brief Initializes a file_t from an argv-style file list.
 *
 * Sets @self up with the file_t methods (via setFile()), allocates a
 * NULL-terminated array of paths sized for the arguments after argv[0],
 * validates each entry with checkFiles(), and copies the surviving names
 * into the array with strndup(). @name is expected to follow the usual
 * argv convention: index 0 is the program name and is skipped, so
 * @numFile must be argc and the number of files actually loaded is
 * numFile - 1. Because calloc() zero-initializes the array, the last
 * slot is implicitly NULL and clearFiles()/readFiles() can rely on the
 * sentinel without an explicit assignment.
 *
 * The function aborts the process on every error path:
 *   - numFile <= 1 (i.e. no filename after argv[0]) exits with
 *     err_param and the message "It has no parameters.", which is
 *     misleading in argv terms: there are parameters, just no file
 *     arguments;
 *   - a failing checkFiles() releases the partially built list via
 *     self->clearFiles() and exits with ERROR (the diagnostic on
 *     stderr comes from checkFiles() itself);
 *   - calloc() or strndup() failure releases the list and exits with
 *     exitError(err_mem, ...).
 * There is no return-based error path, so callers cannot observe a
 * partial failure; the only observable non-zero outcome is process
 * termination. On success the function returns 0 and @self owns the
 * copied strings, which clearFiles() will free later.
 *
 * @param self    File wrapper to initialize. Must not be NULL and must
 *                point to caller-owned storage (stack or heap) large
 *                enough to hold the struct.
 * @param numFile Number of entries in @name, argv-style (argc).
 * @param name    Argv-style array of strings; @name[0] is skipped and
 *                entries @name[1..numFile-1] are treated as paths.
 * @return int    0 on success. Any failure terminates the process
 *                instead of returning, so the return value is only
 *                meaningful when the function completes.
 */
int initFile(file_t *self, int numFile, char **name)
{
	if (numFile <= 1)
		exit(exitError(err_param, "It has no parameters."));

	setFile(self);
	self->files = calloc(numFile, sizeof(char *));

	if (!self->files)
		exit(exitError(err_mem, "memory allocation in files"));
	for (int i = 0; i < (numFile - 1); i++) {
		int sizeFile = strlen(name[i + 1]);

		if (checkFiles(name[i + 1], sizeFile) == ERROR) {
			self->clearFiles(self);
			exit(ERROR);
		}
		self->files[i] = strndup(name[i + 1], sizeFile);

		if (!self->files[i]) {
			self->clearFiles(self);
			exit(exitError(err_mem, "memory allocation in strndup"));
		}
	}
	return 0;
}
