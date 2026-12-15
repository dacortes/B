# B Compiler - A B Language Compiler

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Made with Flex](https://img.shields.io/badge/Made%20with-Flex-blue.svg)](https://github.com/westes/flex)
[![Made with Bison](https://img.shields.io/badge/Made%20with-Bison-purple.svg)](https://www.gnu.org/software/bison/)

A compiler for the **B** programming language, implemented using **Flex** (lexical analyzer) and **Bison** (parser). This project translates B source code into **i386 GNU assembly**, using syntax-directed translation with no AST, and links against a small `brt0.o` runtime that provides `_start` and `syscall`.

## 📋 Table of Contents

- [About B](#about-b)
- [Features](#features)
- [Project Structure](#project-structure)
- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Manual Testing](#manual-testing)
- [Automated Test Suite](#automated-test-suite)
- [How It Works](#how-it-works)
- [Limitations](#limitations)
- [Future Improvements](#future-improvements)
- [Contributing](#contributing)
- [License](#license)

---

## 📖 About B

**B** is a programming language created by **Ken Thompson** at Bell Labs in 1969, designed for the PDP-7 and later the PDP-11 minicomputers. It is the direct predecessor of C and shares much of its syntax.

### Key Characteristics of B

- **Typeless** — all variables are machine words
- **C-like syntax** — the foundation of C
- **Minimalistic** — small but expressive language

### Why B?

This project was developed as part of the **42 School** curriculum to understand:

- How compilers work internally
- Lexical analysis with Flex
- Syntax analysis with Bison
- Code generation for the i386 architecture
- Syntax-directed translation without an AST

---

## ✨ Features

### Supported Language Constructs

- ✅ Functions with 0..N parameters
- ✅ `auto` local declarations (single and comma-separated lists)
- ✅ `extrn` external declarations (single and comma-separated lists)
- ✅ Globals and per-function scopes
- ✅ `if` / `else`, including nested and dangling-else
- ✅ `while` loops with `break` and `continue`
- ✅ `for` loops with optional `init`, `cond`, `incr` (including `for(;;)`)
- ✅ `return` (with value) and `return;` (no value)
- ✅ Recursion
- ✅ Function pointers and indirect calls through expressions
- ✅ Array declarations (`auto a[N];`) and indexing
- ✅ Pointer arithmetic on string literals and extern symbols
- ✅ String literals with C-style escapes (`\n`, `\t`, `\0`, `\xNN`, `\NNN`)
- ✅ Character literals (`'A'`, `'\n'`, …)

### Supported Operators

- ✅ Arithmetic: `+ - * / %`, unary `-`
- ✅ Relational: `< <= > >= == !=`
- ✅ Logical: `&& || !`
- ✅ Bitwise: `& | ^`
- ✅ Shifts: `<< >>`
- ✅ Assignment and compound assignments (`=`, `+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=`)
- ✅ Pre/post increment and decrement: `++i`, `i++`, `--i`, `i--` (on lvalues, including indexed ones: `++a[1]`)
- ✅ Ternary `?:` and comma operator
- ✅ C-style comments (`/* ... */`)

### Code Generation

- ✅ Intel-syntax GNU assembly (`.intel_syntax noprefix`)
- ✅ Function descriptor `.long name + 4` before each function label (B convention: symbol = pointer to function)
- ✅ Two-step external access (`lea eax, "name"; mov eax, [eax]`)
- ✅ cdecl-compatible argument layout (`[ebp+8]`, `[ebp+12]`, …)
- ✅ Single `leave`/`ret` epilogue per function
- ✅ Array indexing scales by 4 for local arrays and by 1 for pointer/string bases (word vs byte addressing)
- ✅ `argc` / `argv` / `envp` delivered by `brt0.o` into `main`

### Tooling

- ✅ `-DDEBUG` build mode with lexer/parser trace to stderr
- ✅ `make check` (checkpatch.pl pass)
- ✅ `make test` (57-case end-to-end suite, `[SUMMARY] passed=N failed=M total=T`)
- ✅ `make clean` / `make fclean`

### Planned / Not Implemented

- [ ] `switch` / `case`
- [ ] Labels, `goto`, and internal declarations
- [ ] Floating point
- [ ] B standard library (separate directory with its own Makefile)
- [ ] Peephole optimizations

---

## 📁 Project Structure

```text
B/
├── Makefile                 # Root build system (all, check, test, clean, fclean, re)
├── README.md
├── brt0.o                   # Runtime: _start, syscall (linked into every B binary)
├── inc/                     # Public headers
│   ├── buffer.h
│   ├── errors.h
│   ├── labels.h
│   └── symbol_table.h
├── src/
│   ├── buffer.c             # Output buffer (emit / flush_output / clear_buffer)
│   ├── errors.c             # exitError helper + err_* codes
│   ├── labels.c             # Unique label generator
│   ├── symbol_table.c       # Functions and variable tables
│   ├── lex/
│   │   └── b.l              # Flex lexer
│   └── yacc/
│       └── b.y              # Bison grammar + codegen
├── scripts/
│   └── checkpatch.pl        # Kernel-style linter used by `make check`
└── tests/
    ├── Makefile             # Test build + `make test`
    ├── cases/               # 57 B source cases with `/* TEST: ... */` metadata
    └── src/                 # C unit tests for errors/ and file/
```

---

## 🛠️ Requirements

- **Flex** (lexical analyzer generator)
- **Bison** (parser generator)
- **GCC** with 32-bit multilib (`gcc -m32`)
- **GNU Make**
- **i386 linker** (`ld -m elf_i386`)
- **i386 architecture support** (32-bit)

### Installing Dependencies

#### Ubuntu / Debian

```bash
sudo apt-get update
sudo apt-get install flex bison gcc make gcc-multilib
```

`gcc-multilib` is required for `-m32`; `ld -m elf_i386` comes with binutils which is already part of the base toolchain.

#### macOS (Homebrew)

```bash
brew install flex bison gcc make
```

Note: this compiler targets **i386 Linux** ELF. Building on macOS produces Mach-O objects and cannot be linked against `brt0.o` (which is an ELF32 relocatable). Use a Linux container or VM to run the binaries end-to-end.

#### Arch Linux

```bash
sudo pacman -S flex bison gcc make
```

### 📦 Installation

**1. Clone the repository**

```bash
git clone git@github.com:dacortes/B.git
cd B
```

**2. Build the compiler**

```bash
make
```

This produces the `B` binary in the repository root.

---

## 🚀 Usage

```bash
./B < input.b > output.s
```

- `input.b` — your B source code (read from **stdin**)
- `output.s` — the generated **i386 GNU assembly** (written to **stdout**)
- Diagnostics — written to **stderr**

To assemble and link a generated `.s` you need to pass through `gcc` in `-m32` mode and `ld` with `brt0.o` (which provides `_start` and `syscall`). See [Manual Testing](#manual-testing) below.

---

## 🧪 Manual Testing

The compiler only produces **assembly**; turning it into a runnable binary requires assembling and linking with the provided runtime. The canonical pipeline (same one the evaluator uses) is:

```bash
./B < source.b > /tmp/out.s                                   # 1. compile B -> asm
gcc -c -m32 -x assembler /tmp/out.s -o /tmp/out.o             # 2. assemble
ld -m elf_i386 /tmp/out.o brt0.o -o /tmp/out                  # 3. link (brt0.o gives _start)
/tmp/out                                                      # 4. run
echo $?                                                       # -> program's exit code
```

A few concrete cases:

### Hello world (write syscall)

```bash
cat > /tmp/hw.b <<'EOF'
main(){
    extrn syscall;
    auto s;
    s = "hello, world\n";
    syscall(4, 1, s, 13);
    return(0);
}
EOF

./B < /tmp/hw.b > /tmp/hw.s
gcc -c -m32 -x assembler /tmp/hw.s -o /tmp/hw.o
ld -m elf_i386 /tmp/hw.o brt0.o -o /tmp/hw
/tmp/hw
# prints: hello, world
```

`syscall` is exported by `brt0.o` and follows the Linux i386 syscall ABI: `syscall(number, a1, a2, a3)`. `4` = `write`, fd `1` = stdout.

### Exit code via return

```bash
printf 'main(){ return(42); }\n' | ./B > /tmp/r.s
gcc -c -m32 -x assembler /tmp/r.s -o /tmp/r.o
ld -m elf_i386 /tmp/r.o brt0.o -o /tmp/r
/tmp/r; echo "exit=$?"
# prints: exit=42
```

The value returned by `main` becomes the process exit code (the low 8 bits, as usual on POSIX).

### argc / argv / envp

`brt0.o` calls `main(argc, argv, envp)` with the C ABI. You can read them as regular parameters:

```bash
printf 'main(argc){ return(argc); }\n' | ./B > /tmp/a.s
gcc -c -m32 -x assembler /tmp/a.s -o /tmp/a.o
ld -m elf_i386 /tmp/a.o brt0.o -o /tmp/a
/tmp/a one two three; echo "argc=$?"
# prints: argc=4  (program name + 3 args)
```

### Calling convention and descriptors (what the assembly looks like)

Each B function is emitted with a B-style **descriptor** immediately before its label, so the symbol name designates a **pointer to the function**:

```asm
.globl main
main:
        .long main + 4       ; descriptor: "address of function body"
        enter 0, 0
        ...
        leave
        ret
```

That is why function calls go through a pointer:

```asm
lea eax, "foo"               ; address of the descriptor
mov eax, [eax]               ; dereference -> address of foo
call eax
```

For **extern** symbols the two-step pattern is the same (`lea` + `mov`). The `brt0.o` runtime exposes `syscall`; if you declare `extrn syscall;` your program can call it just like any other function.

### Debugging the assembly

If a test fails, examine the `.s`:

```bash
./B < /tmp/hw.b
# prints the full assembly to stdout; redirect if you want to read it
# look for the main label, .long main + 4, .section .rodata, and the
# call sequence
```

Common things to check:

- **No `_start`** in the generated asm. `_start` is provided by `brt0.o`. If you see `_start` in the `.s`, the compiler is broken.
- **`.long <name> + 4`** before each function label (descriptor).
- **Extern access** via `lea eax, "name"` + `mov eax, [eax]`.
- **Strings** in `.section .rodata`, with a length prefix: `.long .LC0 + 4` followed by `.string "..."`.
- **Array indexing** uses `shl eax, 2` (×4) for local arrays and no scaling for pointer/string bases.

### `-DDEBUG` build

For grammar/lexer tracing:

```bash
make fclean && make DEBUG=1
```

Then any invocation prints `[LOG]` lines on stderr for every reduction — useful to see why a particular construct is failing to parse.

---

## 🧪 Automated Test Suite

```bash
make test
```

Delegates to `tests/Makefile test`, which:

1. Builds the test runner.
2. Walks `tests/cases/*.b`.
3. For each file, reads the metadata from the **first line**:
   - `/* TEST: expected_exit=N */` — compile, assemble, link, run; PASS if exit code is `N`
   - `/* TEST: expected_compile_error=1 */` — compile only; PASS if the compiler exits non-zero and writes to stderr
4. Prints `[PASS] <name>` or `[FAIL] <name>: …` per case.
5. Prints `[SUMMARY] total=57 passed=N failed=M`.

The suite currently covers 57 cases: arithmetic, comparison, logical, bitwise, shifts, unary minus, control flow (`if`/`else`, `while`, `for`, `break`, `continue`), recursion, multi-argument calls, strings, arrays, pointers, `++`/`--` (pre/post), truthy semantics, comments, and compile-error paths.

```bash
make check   # code style (scripts/checkpatch.pl)
make clean   # remove objects
make fclean  # remove objects + B + generated sources
make re      # fclean + all
```

---

## ⚙️ How It Works

The compiler is **AST-free** and uses **syntax-directed translation**: each reduction in the Bison grammar immediately emits i386 assembly via `emit()`, so the program is never stored as a tree. Memory usage is limited to the symbol table, the parser stack, and the output buffer.

### Pipeline

1. **Lexer** (`src/lex/b.l`) tokenizes B source into identifiers, keywords, operators, numeric and string literals, and comments.
2. **Parser** (`src/yacc/b.y`) consumes tokens and, on each reduction, emits assembly directly into the output buffer.
3. **Output** is flushed to stdout with `flush_output()`.
4. **Assembly** (`gcc -c -m32 -x assembler`) turns the text into an i386 relocatable object.
5. **Link** (`ld -m elf_i386 … brt0.o`) attaches `_start`, which sets up `argc`/`argv`/`envp`, calls `main`, and exits with `main`'s return value.

### Codegen at a glance

| B construct | x86 (Intel syntax) |
|---|---|
| `return(e)` | value in `eax`, then `jmp .L_end_fn` |
| `if(c) s` | `cmp eax, 0` + `je .Lend` |
| `if(c) s1 else s2` | `cmp` + `je .Lelse`, `jmp .Lend`, `.Lelse:` |
| `while(c) s` | `.Lcond: c; cmp; je .Lend; s; jmp .Lcond; .Lend:` |
| `for(init; cond; incr) body` | lowered to a `while` shape with a `.Lincr:` block |
| `a[b]` | `*(a + 4*b)` for local arrays; `*(a + b)` (byte offset) for pointer/string bases |
| `foo(args)` | args pushed in cdecl order, `call eax` through the descriptor |
| `f` (identifier) | `lea eax, "f"; mov eax, [eax]` |
| `"str"` | `.section .rodata; .LCn: .long .LCn + 4; .string "str"` |
| `i++` (post) | load, save old in `eax`, inc in `ecx`, store, return old |
| `++i` (pre) | load, inc, store, return new |
| `++a[1]` | address of `a[1]`, load, inc, store, return new |
| `!x` | `cmp eax, 0; sete al; movzx eax, al` |
| `-x` | `neg eax` |
| `a % b` | `mov edx, 0; idiv ebx; mov eax, edx` |
| `a << b` | `mov ecx, eax; pop eax; shl eax, cl` |

---

## 🚧 Limitations

These are **known** gaps relative to Thompson's B specification; the subject's mandatory part does not require them:

- `switch` / `case` — not implemented
- Labels, `goto`, and internal declarations — ambiguous in the assignment, not implemented
- Floating point — not implemented (no B `float`)
- Standard library — not implemented (programs use raw `syscall(nr, ...)` from `brt0.o`)
- No optimizer beyond the natural compactness of the AST-free emitter
- Diagnostics are terse (`Error: syntax error`) — the compiler prioritizes valid input over rich error messages

---

## 🔮 Future Improvements

- `switch` / `case` lowering to a chain of `cmp`/`je`
- `goto` and labels (simple `jmp` to a per-function local label)
- A tiny B standard library (`putchar`, `char`, `getchar`, `strlen`) in a separate directory with its own Makefile
- Peephole cleanup: fold `push eax; pop ebx` into `mov ebx, eax` where safe; drop redundant `mov edx, 0` before `idiv` when the operand is known non-negative
- Richer diagnostics: line numbers, token context, expected vs. found
- Sanitizer CI (`-fsanitize=address,undefined`) on the test suite

---

## 🤝 Contributing

This is a 42 School project; contributions are welcome via pull requests. Please run:

```bash
make check    # checkpatch.pl must stay clean on touched files
make test     # 57/57 cases must remain green
```

before submitting any change. Keep the code style consistent with the Linux kernel (2-tab indentation, K&R braces, Doxygen-style doc comments in English).

---

## 📜 License

MIT — see [LICENSE](LICENSE) for details.