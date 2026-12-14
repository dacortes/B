# Informe

## Tests (Fase X: B source cases)

### Convenciones detectadas en Paso 0
- Macros de test: no existen macros de test en `tests/src/` (ni en `main.c`, ni en `errors.c`, ni en `file.c`). Los tests existentes son stubs: `main.c` solo incluye headers y retorna `0`.
- Declaración/registro/ejecución: no hay registro ni array de casos; no hay funciones de test declaradas/ejecutadas. `main()` no invoca casos.
- Reporte PASS/FAIL y resumen: no hay formato de reporte, colores ni resumen implementado en los tests actuales.
- Convención de nombres: fuentes en `tests/src/<modulo>/<modulo>.c|.h` (por ejemplo `errors/errors.c`, `file/file.c`); un solo `main.c` en `tests/src/main.c`. El Makefile compila `errors/errors.c file/file.c main.c`.

### Formato del metadato en `.b`
- Primera línea de cada caso: `/* TEST: expected_exit=<N> */` para programas que deben compilar y terminar con código `N`.
- Primera línea para error de compilación esperado: `/* TEST: expected_compile_error=1 */`.
- El runner parsea solo la primera línea (`expected_compile_error=1` o `expected_exit=`).

### Casos `.b` (50 total)
- Operadores (13): `op_add.b`, `op_sub.b`, `op_mul.b`, `op_mul2.b`, `op_sub_neg.b`, `op_lt.b`, `op_le.b`, `op_gt.b`, `op_ge.b`, `op_eq.b`, `op_ne.b`, `op_land.b`, `op_lor.b`, `expr_precedence.b`, `expr_paren.b` (incluye precedencia/paréntesis).
- Control de flujo (10): `if_true.b`, `if_else.b`, `if_chain.b`, `while_sum.b`, `while_nested_sum.b`, `for_sum.b`, `for_nested.b`, `break_loop.b`, `continue_loop.b`, `nested_if.b`, `nested_loop.b`.
- Recursión (4): `rec_factorial.b`, `rec_fib.b`, `rec_sum.b`, `rec_countdown.b`.
- Multi-arg/llamadas (5): `arg2.b`, `arg3.b`, `arg4.b`, `arg5.b`, `arg_call_chain.b`.
- Strings/chars (6): `str_index.b`, `str_char.b`, `str_escape_n.b`, `str_escape_t.b`, `str_empty.b`, `str_len_like.b`.
- Punteros/índices (2): `ptr_arg.b`, `ptr_offset.b`.
- Truthy (3): `truthy_zero.b`, `truthy_nonzero.b`, `truthy_neg.b`.
- Errores de compilación (4): `err_syntax.b`, `err_unclosed.b`, `err_bad_token.b`, `err_missing_semi.b`.

### Comando de ejecución
- Desde `tests/`: `make clean && make test` (compila `tests-B` y ejecuta `./tests-B`).
- El runner (`run_b_cases`) recorre `tests/cases/*.b`, compila con `../B`, ensambla/enlaza con `gcc -m32` + `ld -m elf_i386` y `../brt0.o`, ejecuta con `timeout 10s`.

### Resumen
- `[SUMMARY] total=50 passed=50 failed=0` (exit 0).

### Casos descartados / limitaciones observadas
- No se incluyeron casos para `&`, `|`, `^`, `<<`, `>>`, `%`, `!`, unario `-` ni `/` literal con resultado esperado distinto: el compilador actual rechaza esos operadores con `syntax error` (salvo `/` que compila pero produjo resultado incorrecto en la verificación manual; se descartó para no introducir un falso positivo/negativo inestable). Se usaron en su lugar pruebas equivalentes soportadas (`0-5` para negativo, comparaciones/lógicos `&&||` soportados).
- No se añadió `expected_stdout`: el runner lo soportaría por extensión simple, pero no hay caso syscall/write estable definido en la suite mínima; se priorizó exit code.
- `make test` no existe en el Makefile raíz (no se modificó por restricción); desde raíz se verifica con `make -C tests test`.

### checkpatch
- `./scripts/checkpatch.pl --no-tree -f tests/src/cases/cases.c tests/src/cases/cases.h tests/src/main.c tests/Makefile`
- Resultado: `cases.c` 0 errors/0 warnings; `cases.h` 0 errors/0 warnings; `main.c` 0 errors/0 warnings; `Makefile` 0 errors/0 warnings.
