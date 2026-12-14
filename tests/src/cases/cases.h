/* SPDX-License-Identifier: GPL-2.0 */
#ifndef CASES_H
#define CASES_H

/**
 * DECLARE_B_TEST - declare a B source test case entry
 * @name: display name
 * @path: path to the .b source file
 *
 * Minimal declaration macro for B source cases. New for this test runner.
 */
#define DECLARE_B_TEST(name, path) { (name), (path) }

/**
 * struct b_test_case - descriptor for a B source test case
 * @name: display name
 * @path: path to the .b source file
 */
struct b_test_case {
	const char *name;
	const char *path;
};

/**
 * run_b_cases - execute all .b source tests from the cases directory
 * @dir: path to the directory containing .b files
 * @compiler: path to the B compiler binary
 * @brt0: path to the brt0.o runtime object
 *
 * Return: number of failed tests
 */
int run_b_cases(const char *dir, const char *compiler, const char *brt0);

#endif
