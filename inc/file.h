/* SPDX-License-Identifier: GPL-2.0 */
/**
 * @file file.h
 * @brief Public interface for the file_t wrapper used by the B compiler.
 *
 * Declares the file_t object that bundles the file list, the accumulated
 * buffer and the per-object methods. The struct is intentionally
 * concrete (methods stored as function pointers in the struct itself)
 * rather than dispatched through a separate ops table, matching the
 * style used by the rest of the compiler. Only initFile() is exported
 * as a free function; everything else is reached through the bound
 * methods on the instance.
 */
#ifndef FILE_H
# define FILE_H

#include <symbol_table.h>
#include <errors.h>
#include <unistd.h>

typedef struct file_s file_t;

/**
 * @struct file_s
 * @brief Bundle of files, buffer and methods for a single compilation unit.
 *
 * A file_t owns the list of paths it was initialized with, the raw text
 * accumulated from those files (or from stdin, depending on how it was
 * set up), and the scratch buffer used while reading. The method
 * pointers are bound once by setFile() and are the only supported entry
 * points for reading, buffering and releasing the owned memory.
 *
 * The struct is designed for caller-owned storage: it is created with
 * setFile() on a stack or heap slot, populated with initFile() or
 * readFiles(), and disposed with clear(). Calling a method on an
 * uninitialized (zeroed) file_t jumps through a NULL pointer, so the
 * caller is expected to run setFile() before anything else.
 */
struct file_s {
	char	**files;
	char	*buffer;
	char	*line;

	size_t	lenLine;
	size_t	lenBuff;
	int (*readFiles)(file_t *self);
	int (*addBuffer)(file_t *self, FILE *fp);
	void (*clearFiles)(file_t *self);
	void (*clear)(file_t *self);
};

typedef struct file_s file_t;

/**
 * @brief Initializes a file_t from an argv-style file list.
 *
 * Runs setFile() to bind the methods, allocates a NULL-terminated
 * array sized for the file arguments (entries 1..numFile-1 of @name,
 * following the argv convention where @name[0] is the program name),
 * validates each path with checkFiles() and stores a copy with
 * strndup(). The array is calloc()'d so its trailing slot is already
 * NULL and clearFiles()/readFiles() can rely on the sentinel.
 *
 * The function aborts the process on every error path: missing file
 * arguments, invalid extension/permissions from checkFiles(), or
 * allocation failure all terminate via exit(). The return value is
 * therefore only meaningful when the function completes, in which
 * case it is always 0.
 *
 * @param self    file_t to initialize. Must not be NULL and must point
 *                to caller-owned storage.
 * @param numFile Number of entries in @name, argv-style (argc).
 * @param name    Argv-style array; @name[0] is skipped and entries
 *                @name[1..numFile-1] are treated as B source paths.
 * @return int    0 on success; never returns on failure.
 */
int	initFile(file_t *self, int numFile, char **name);
#endif
