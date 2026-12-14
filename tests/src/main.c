// SPDX-License-Identifier: GPL-2.0
#include <errors.h>
#include <file.h>
#include <cases.h>

/**
 * main - run the test suite
 *
 * Return: number of failed B source cases, or 0 when all pass
 */
int main(void)
{
	int fails = 0;

	fails += run_b_cases("cases", "../B", "../brt0.o");
	return fails;
}
