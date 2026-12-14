/* SPDX-License-Identifier: GPL-2.0 */
#ifndef LABELS_H
#define LABELS_H

#include <stdio.h>
#include <stdlib.h>

/**
 * @var label_count
 * @brief Next numeric suffix to be handed out by new_label().
 *
 * Module-private in practice; declared here so that the header mirrors
 * the symbol exposed by labels.c. Consumers should treat it as
 * read-only and prefer new_label() rather than reading the counter
 * directly.
 */
extern int label_count;

/**
 * @brief Allocates a new label string with a numeric suffix.
 *
 * Returns a heap-allocated string of the form "<tag><counter>",
 * where <counter> is the current label_count, and advances
 * label_count so the next call yields a different label. The
 * returned string is owned by the caller, who must free() it.
 * Returns NULL if the allocation fails; in that case the counter
 * is left unchanged.
 *
 * @param tag Prefix string prepended to the numeric suffix (e.g. ".L").
 * @return char * Newly allocated label string, or NULL on allocation failure.
 */
char *new_label(const char *tag);

/**
 * @brief Allocates a new label string with a numeric suffix.
 *
 * Same contract as new_label(), but driven by the string_count
 * counter used for string literals. The two counters are
 * independent, so callers that share a single namespace (e.g. all
 * ".L" labels) must ensure the prefixes differ or route everything
 * through the same function to avoid collisions.
 *
 * @param tag Prefix string prepended to the numeric suffix (e.g. ".LC").
 * @return char * Newly allocated label string, or NULL on allocation failure.
 */
char *new_label_str(const char *tag);

#endif
