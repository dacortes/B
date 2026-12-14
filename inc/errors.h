/* SPDX-License-Identifier: GPL-2.0 */
#ifndef ERRORS_H
#define ERRORS_H

#include <stdio.h>
#include <stdlib.h>
#include <symbol_table.h>

enum errors_e {
	err_param = 1,
	err_mem,
};

typedef enum errors_e errors;

int exitError(int numErr, char *str);
#endif
