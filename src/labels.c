// SPDX-License-Identifier: GPL-2.0
#include <labels.h>

int	label_count;
int	string_count;

/**
 * @brief Counts the decimal digits needed to represent an integer.
 *
 * Returns the number of characters required by "%d" for @num, ignoring
 * any sign. Zero and negative values both yield 1 (the sign is not
 * counted), which makes the result directly usable as the digit budget
 * for sprintf()-style formatting. The function does not use the return
 * path of any libc routine, so it is safe to call before allocating
 * the destination buffer.
 *
 * @param num Value whose decimal length is being measured.
 * @return int Number of decimal digits, at least 1.
 */
static int	len_num(int num)
{
	int	len;

	len = 0;
	if (num <= 0)
		len++;
	while (num) {
		len++;
		num = num / 10;
	}
	return (len);
}

/**
 * @brief Allocates a new label string with a numeric suffix.
 *
 * Builds "<tag><counter>" where <counter> is the current value of the
 * global label_count, then increments label_count so that the next call
 * produces a different label. The buffer is sized for the decimal
 * digits of the current counter plus two bytes; callers must ensure
 * @tag fits within that budget or sprintf() will overflow. The returned
 * string is heap-allocated and owned by the caller, who must free() it.
 * On allocation failure the counter is not incremented and NULL is
 * returned.
 *
 * @param tag Prefix string prepended to the numeric suffix (e.g. ".L").
 * @return char * Newly allocated label string, or NULL on allocation failure.
 */
char *new_label(const char *tag)
{
	char *label = calloc(len_num(label_count) + 2, sizeof(char));

	if (!label)
		return NULL;
	sprintf(label, "%s%d", tag, label_count++);
	return label;
}

/**
 * @brief Allocates a new label string with a numeric suffix.
 *
 * Builds "<tag><counter>" where <counter> is the current value of the
 * global string_count, then increments string_count so that the next
 * call produces a different label. The buffer is sized for the decimal
 * digits of the current counter plus two bytes; callers must ensure
 * @tag fits within that budget or sprintf() will overflow. The returned
 * string is heap-allocated and owned by the caller, who must free() it.
 * On allocation failure the counter is not incremented and NULL is
 * returned.
 *
 * @param tag Prefix string prepended to the numeric suffix (e.g. ".L").
 * @return char * Newly allocated label string, or NULL on allocation failure.
 */
char *new_label_str(const char *tag)
{
	char *label = calloc(len_num(string_count) + 2, sizeof(char));

	if (!label)
		return NULL;
	sprintf(label, "%s%d", tag, string_count++);
	return label;
}
