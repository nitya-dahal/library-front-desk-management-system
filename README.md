## Library Front Desk Management System (32-bit x86 NASM Assembly)

A low-level, menu-driven CLI application written entirely in **32-bit x86 NASM Assembly** for Linux (`int 0x80` kernel system calls), developed for the **Computer System Low Level Techniques (CT073-3-2-CSLLT)** individual assignment at Asia Pacific University (APU).

The system simulates a complete library circulation desk—featuring PIN-protected librarian authentication, real-time stock tracking, borrower loan limits, case-insensitive borrower lookup, bubble sorting by due date, simulated calendar progression, and tiered overdue fine calculation—without relying on `libc` or any external libraries.

---

## Table of Contents
- [Features](#features)
- [System Rules & Policies](#system-rules--policies)
- [Architecture & Technical Implementation](#architecture--technical-implementation)
- [Sample Terminal Output](#sample-terminal-output)
- [Installation & Build Instructions](#installation--build-instructions)
- [Reverse Engineering & Security Notes](#reverse-engineering--security-notes)
- [Repository Structure](#repository-structure)

---

## Features

- **Librarian PIN Authentication (`do_login`):** Protects system access with a 4-digit PIN (`1234`) and a 3-attempt lockout counter (`EDI`) that terminates the process upon three consecutive failures.
- **Indirect Jump-Table Menu Dispatcher (`main_menu`):** Routes validated choices (`0–7`) in $O(1)$ time via `jmp [menu_table + ebx*4]` with per-option 256-color ANSI themes and UTF-8-aware centered headers (`print_centered` / `str_display_len`).
- **1. View Catalogue (`do_catalogue`):** Lists all 5 library titles with live `available / total` copy counts color-coded in green (in stock) or red (`0` copies remaining).
- **2. Check Out a Book (`do_checkout`):** Validates book selection (`1–5`), stock availability, free loan slot availability (max `10`), borrower name (`1–20` chars, no leading space), per-borrower loan cap (max `3` active books, case-insensitive), and loan duration (`1–30` days), then computes `due_day = today + period` and decrements stock.
- **3. View Active Loans (`do_loans`):** Two-pass table renderer (`show_loans_table`) displaying slot number, borrower name, book title, due day, and real-time status (`On time` in green or `OVERDUE (X days)` in red).
- **4. Search Loans by Borrower (`do_search`):** Filters active loans using custom case-insensitive ASCII string comparison (`str_compare_ci`).
- **5. Return a Book (`do_return`):** Computes days overdue, invokes the tiered fine calculator (`calc_fine`), prints an itemized return receipt (`RM x.xx`), increments book stock, and zeroes out the 48-byte loan record (`mem_zero`).
- **6. Sort Loans by Due Date (`do_sort`):** Performs an in-place **Bubble Sort** (`sort_loans` / `swap_records`) ordering active loans by earliest due date first while sinking empty slots (`0xFFFFFFFF`) to the bottom.
- **7. Advance Calendar (`do_advance`):** Advances the simulated day counter (`today`, starting at Day `1`) by `1–365` days to test due-date transitions and overdue fines immediately.
- **0. Exit (`do_exit`):** Cleanly terminates the process with exit code `0` via `sys_exit`.

---

## System Rules & Policies

| Parameter | Constraint / Policy |
| :--- | :--- |
| **Default Librarian PIN** | `1234` (maximum `3` attempts before system lock) |
| **Book Catalogue** | `5` fixed titles (`12` total copies across the collection) |
| **Concurrent Loan Capacity** | Maximum `10` active loan records (`480` bytes in `.bss`) |
| **Per-Borrower Limit** | Maximum `3` active loans per borrower (case-insensitive match) |
| **Borrower Name Rules** | `1–20` characters; cannot be empty or begin with a space (`0x20`) |
| **Loan Period** | `1–30` days |
| **Calendar Simulation** | Starts at Day `1`; advances manually by `1–365` days |
| **Overdue Fine Policy** | **Days 1–7 overdue:** `RM 0.50` (`50` sen) per day<br>**Day 8+ overdue:** `RM 1.00` (`100` sen) per day<br>**Maximum fine cap:** `RM 20.00` (`2000` sen) |

---

## Architecture & Technical Implementation

The source code (`library.asm`) is built for the **32-bit x86 Linux ABI (ELF32)** using Intel syntax and direct kernel interrupts (`int 0x80`):

### 1. Memory Sections (`.data` & `.bss`)
- **`.data`:** Stores initialized strings, ANSI 256-color escape codes, parallel catalogue lookup arrays (`book_titles`, `book_stock`, `book_total`), per-option UI theme tables (`option_colors`, `option_titles`, `option_widths`), and the function pointer dispatch table (`menu_table`).
- **`.bss`:** Reserves zero-initialized runtime memory including `input_buf` (`32` bytes), `name_buf` (`32` bytes), `num_buf` (`12` bytes), and the `480`-byte `loans` array (`10` records × `48` bytes).

### 2. Fixed-Size Loan Record Layout (`48` Bytes)
Each slot in `loans` is accessed via `loan_ptr` (`loans + index * 48`) with deterministic field offsets:

| Offset | Size | Field | Description |
| :--- | :--- | :--- | :--- |
| `0` | `4` bytes (`dword`) | `OFF_ACTIVE` | `1` = active loan, `0` = free slot |
| `4` | `4` bytes (`dword`) | `OFF_BOOK` | Book index (`0` to `4`) |
| `8` | `4` bytes (`dword`) | `OFF_OUT` | Simulated calendar day checked out |
| `12` | `4` bytes (`dword`) | `OFF_DUE` | Due day (`checkout_day + loan_period`) |
| `16` | `32` bytes | `OFF_NAME` | Zero-terminated borrower name string |

### 3. Low-Level Engineering Highlights
- **Direct Linux Kernel Syscalls:** Uses `sys_read` (`eax = 3`), `sys_write` (`eax = 4`), and `sys_exit` (`eax = 1`) via `int 0x80`—zero external library dependencies.
- **Buffer-Safe Keyboard Reader (`read_input`):** Reads `stdin` one byte at a time until `\n` (`0x0A`) or `EOF`; characters exceeding `INPUT_MAX - 1` are consumed and discarded so excess input never spills into subsequent prompts.
- **Integer-Only Currency Formatting (`print_money`):** Stores all monetary amounts in whole `sen` and uses `div ebx` (`ebx = 100`) to extract Ringgit (`EAX`) and sen (`EDX`), zero-padding single-digit remainders (e.g., `50` → `RM 0.50`, `350` → `RM 3.50`).
- **UTF-8 Column Alignment (`str_display_len`):** Skips UTF-8 continuation bytes (`(byte & 0xC0) == 0x80`) when measuring box-drawing characters so multi-byte headings center accurately in terminal columns.

---

## Sample Terminal Output

```text
╔══════════════════════════════════════════════╗
          LIBRARY FRONT DESK SYSTEM
╚══════════════════════════════════════════════╝

Enter librarian PIN: 1234

Login successful. Welcome!

Press ENTER to continue

```

```text
╔══════════════════ MAIN MENU ═════════════════╗
 Calendar day : 15
╠══════════════════════════════════════════════╣
 1. View catalogue
 2. Check out a book
 3. View active loans
 4. Search loans by borrower
 5. Return a book
 6. Sort loans by due date
 7. Advance calendar
 0. Exit
╚══════════════════════════════════════════════╝

Choose an option: 3

                 == ACTIVE LOANS ==

 No. Borrower              Book                              Due   Status
 ------------------------------------------------------------------------------
 1   Wazir Ahmed           Computer Organization & Design    8     OVERDUE (7 days)
 2   Nitya Dahal           Clean Code                        15    On time
 3   Nikki                 Introduction to Algorithms        22    On time

Press ENTER to continue

```

---

## Installation & Build Instructions

### Prerequisites

* Linux environment (native Linux, WSL2, or Docker)
* **NASM** (`nasm`)
* **GNU Binutils** (`ld`) and `make`

On Ubuntu / Debian:

```bash
sudo apt update && sudo apt install -y nasm binutils make

```

### Building and Running with `Makefile`

```bash
# Assemble and link into the 32-bit 'library' executable
make

# Run the system
./library

# Remove build artifacts (library.o and library)
make clean

```

### Manual Build Commands

```bash
nasm -f elf32 library.asm -o library.o
ld -m elf_i386 library.o -o library
./library

```

---

## Reverse Engineering & Security Notes

As part of the coursework's binary analysis component, the compiled ELF32 binary was inspected using standard Linux reverse-engineering tools (`file`, `readelf`, `strings`, `nm`, `objdump -d -M intel`, and `gdb`):

* **Static Findings:** Unstripped symbol tables (`.symtab`) expose routine labels (`do_login`, `calc_fine`, `loans`), and `strings` reveals the plaintext PIN (`1234`) at the start of `.data` (`0x0804a000`).
* **Dynamic Memory Inspection:** Inspecting `&loans` in `gdb` (`x/24wx &loans`) confirms little-endian storage of active loan structs in `.bss`.
* **Hardening Recommendations:** Production deployments should hash the PIN rather than storing plaintext ASCII, strip symbol tables (`ld -s` / `strip`), and persist records to disk via `sys_open`/`sys_write`.

---

## Repository Structure

```text
├── library.asm    # Complete 32-bit x86 NASM Assembly source code
├── Makefile       # Build and cleanup automation (nasm + ld)
└── README.md      # Project documentation

```