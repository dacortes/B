/* SPDX-License-Identifier: GPL-2.0 */
#ifndef CASES_H
#define CASES_H

#define END	"\033[m"
#define RED	"\033[1;31m"
#define GREEN	"\033[1;32m"
#define YELLOW	"\033[1;33m"
#define BLUE	"\033[1;34m"
#define TUR	"\033[1;35m"
#define CYAN	"\033[1;36m"
#define ORANGE	"\033[38;5;208m"
#define PURPLE	"\033[38;5;128m"

#define ERROR -1

/* error messages	*/
#define STR_ERR RED"[ERROR]"END
#define STR_SCC GREEN"[SUCCESS]"END
#define STR_WAR YELLOW"[WARNING]"END
#define STR_INF BLUE"[INFO]"END
#define STR_FAIL RED"[FAIL]"END
#define STR_PASS GREEN"[PASS]"END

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
 * @expected_stdout: expected stdout payload, or NULL when unchecked
 */
struct b_test_case {
	const char *name;
	const char *path;
	const char *expected_stdout;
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
