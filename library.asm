; ------------------------------------------------------------------------------
;  CONSTANTS  (%define works like #define in C: pure text substitution)
; ------------------------------------------------------------------------------
%define SYS_EXIT      1             ; Linux system call numbers (int 0x80)
%define SYS_READ      3
%define SYS_WRITE     4
%define STDIN         0
%define STDOUT        1

%define MAX_ATTEMPTS  3             ; PIN attempts allowed
%define INPUT_MAX     32            ; size of the keyboard input buffer
%define MENU_ITEMS    8             ; valid menu choices are 0 .. 7

%define NUM_BOOKS     5             ; books in the catalogue
%define MAX_LOANS     10            ; loan records the system can hold
%define MAX_PER_BORROWER 3          ; borrow limit per person
%define NAME_MAX      20            ; longest borrower name accepted
%define MAX_PERIOD    30            ; longest loan period (days)

; ---- Layout of ONE loan record (48 bytes) ----
;   offset  0 : active flag  (dword, 1 = in use, 0 = free)
;   offset  4 : book index   (dword, 0 .. NUM_BOOKS-1)
;   offset  8 : day checked out
;   offset 12 : due day
;   offset 16 : borrower name (32 bytes, zero-terminated text)
%define LOAN_SIZE     48
%define OFF_ACTIVE    0
%define OFF_BOOK      4
%define OFF_OUT       8
%define OFF_DUE       12
%define OFF_NAME      16

; ---- Fine policy (in sen) ----
%define FINE_TIER_DAYS 7            ; first 7 late days use the low rate
%define FINE_RATE_LOW  50           ; RM0.50 per day  (days 1-7)
%define FINE_RATE_HIGH 100          ; RM1.00 per day  (day 8 onwards)
%define FINE_CAP       2000         ; fine never exceeds RM20.00

; ANSI escape codes for colour (backticks let NASM understand \e as ESC)
%define RESET   `\e[0m`
%define RED     `\e[1;31m`
%define GREEN   `\e[1;32m`
%define YELLOW  `\e[1;33m`

; Screen colours from the 256-colour palette:  \e[1;38;5;<number>m
%define BANNER_COL `\e[1;38;5;222m` ; login banner
%define MENU_COL   `\e[1;38;5;23m`  ; main menu title and border
%define DAY_COL    `\e[1;38;5;65m`  ; "Calendar day"
%define PROMPT_COL `\e[1;38;5;65m`  ; "Choose an option"
%define OPT1_COL   `\e[1;38;5;54m`  ; 1. View catalogue
%define OPT2_COL   `\e[1;38;5;90m`  ; 2. Check out a book
%define OPT3_COL   `\e[1;38;5;126m` ; 3. View active loans
%define OPT4_COL   `\e[1;38;5;162m` ; 4. Search loans
%define OPT5_COL   `\e[1;38;5;198m` ; 5. Return a book
%define OPT6_COL   `\e[1;38;5;197m` ; 6. Sort loans
%define OPT7_COL   `\e[1;38;5;161m` ; 7. Advance calendar
%define OPT0_COL   `\e[1;38;5;23m`  ; 0. Exit
%define CLEAR   `\e[2J\e[H`         ; clear screen + move cursor to top-left

; ------------------------------------------------------------------------------
;  MACROS  (short-hands so the main code stays readable)
; ------------------------------------------------------------------------------
%macro PRINT 1                      ; PRINT label_of_text
    push dword %1
    call print_string
    add  esp, 4
%endmacro

%macro PRINT_INT 1                  ; PRINT_INT register_or_variable
    push dword %1
    call print_int
    add  esp, 4
%endmacro

%macro PRINT_MONEY 1                ; PRINT_MONEY amount_in_sen  -> RM x.xx
    push dword %1
    call print_money
    add  esp, 4
%endmacro

%macro PRINT_INT_PAD 2              ; PRINT_INT_PAD value, column_width
    push dword %2
    push dword %1
    call print_int_pad
    add  esp, 8
%endmacro

%macro PRINT_PADDED 2               ; PRINT_PADDED text_pointer, column_width
    push dword %2
    push dword %1
    call print_padded
    add  esp, 8
%endmacro

%macro READ 1                       ; READ buffer_label  -> length in EAX
    push dword %1
    call read_input
    add  esp, 4
%endmacro

%macro ASK_NUMBER 3                 ; ASK_NUMBER prompt, min, max -> EAX (-1 = invalid)
    push dword %3
    push dword %2
    push dword %1
    call ask_number
    add  esp, 12
%endmacro

%macro ASK_NAME 2                   ; ASK_NAME prompt, buffer -> EAX (1 ok, 0 invalid)
    push dword %2
    push dword %1
    call ask_name
    add  esp, 8
%endmacro

; ==============================================================================
;  DATA SECTION  - initialised data (text messages, tables, starting values)
; ==============================================================================
section .data

pin_correct     db "1234", 0        ; librarian PIN (0 = end-of-string marker)

; ---- Simulated calendar ----
today           dd 1                ; simulated calendar day number

; ---- Catalogue: titles, copies available, copies owned ----
book_titles     dd bt1, bt2, bt3, bt4, bt5
book_stock      dd 3, 2, 4, 1, 2    ; copies on the shelf right now
book_total      dd 3, 2, 4, 1, 2    ; copies the library owns

bt1             db "Introduction to Algorithms", 0
bt2             db "Clean Code", 0
bt3             db "The C Programming Language", 0
bt4             db "Computer Organization & Design", 0
bt5             db "Operating System Concepts", 0

; ---- Login screen ----
msg_title       db CLEAR, BANNER_COL
                db "╔══════════════════════════════════════════════╗", 10
                db "║          LIBRARY FRONT DESK SYSTEM           ║", 10
                db "╚══════════════════════════════════════════════╝", 10, RESET, 0
msg_pin_prompt  db 10, "Enter librarian PIN: ", 0
msg_wrong_pin   db RED, "Incorrect PIN. Attempts left: ", RESET, 0
msg_locked      db 10, RED, "Too many failed attempts. System locked.", RESET, 10, 0
msg_login_ok    db 10, GREEN, "Login successful. Welcome!", RESET, 10, 0

; ---- Main menu ----
msg_menu_top    db CLEAR, MENU_COL
                db "╔══════════════ MAIN MENU ══════════════╗", 10, RESET
                db DAY_COL, "  Calendar day : ", 0
msg_menu_body   db RESET, 10, MENU_COL, "╠═══════════════════════════════════════╣", RESET, 10
                db OPT1_COL, "  1. View catalogue", RESET, 10
                db OPT2_COL, "  2. Check out a book", RESET, 10
                db OPT3_COL, "  3. View active loans", RESET, 10
                db OPT4_COL, "  4. Search loans by borrower", RESET, 10
                db OPT5_COL, "  5. Return a book", RESET, 10
                db OPT6_COL, "  6. Sort loans by due date", RESET, 10
                db OPT7_COL, "  7. Advance calendar", RESET, 10
                db OPT0_COL, "  0. Exit", RESET, 10
                db MENU_COL, "╚═══════════════════════════════════════╝", RESET, 10
                db 10, PROMPT_COL, "Choose an option: ", RESET, 0
msg_invalid     db RED, "Invalid choice. Please enter a number from 0 to 7.", RESET, 10, 0
msg_pause       db 10, "Press ENTER to continue", RESET, 0
msg_bye         db 10, GREEN, "Thank you for using the Library Front Desk System. Goodbye!", RESET, 10, 0

; ---- Small reusable pieces of text ----
msg_newline     db 10, 0
msg_space       db " ", 0
msg_indent      db "  ", 0
msg_slash       db " / ", 0
msg_dot         db ".", 0
msg_zero        db "0", 0
msg_rm          db "RM ", 0
msg_col_green   db GREEN, 0
msg_col_red     db RED, 0
msg_col_reset   db RESET, 0
msg_bad_number  db RED, "Invalid input. Operation cancelled.", RESET, 10, 0
msg_bad_name    db RED, "Invalid name (1-20 characters, cannot start with a space). Cancelled.", RESET, 10, 0
msg_no_loans    db YELLOW, "There are no active loans.", RESET, 10, 0
msg_empty_slot  db RED, "That loan number has no active loan.", RESET, 10, 0

; ---- Catalogue ----
msg_cat_header  db 10, "  No. Title                             Available", 10
                db "  --------------------------------------------------", RESET, 10, 0
msg_ask_book    db 10, "Enter book number (1-5): ", 0

; ---- Checkout ----
msg_ask_name    db "Borrower name (max 20 characters): ", 0
msg_ask_days    db "Loan period in days (1-30): ", 0
msg_no_stock    db RED, "Sorry, no copies of that book are available.", RESET, 10, 0
msg_table_full  db RED, "The loan table is full (10 active loans).", RESET, 10, 0
msg_limit       db RED, "Borrow limit reached: this borrower already has 3 books.", RESET, 10, 0
msg_co_ok       db 10, GREEN, "Checked out successfully!", RESET, 10, "  Book     : ", 0
msg_co_to       db 10, "  Borrower : ", 0
msg_co_due      db 10, "  Due day  : ", 0

; ---- Loan table ----
msg_loan_header db 10, "  No. Borrower              Book                              Due   Status", 10
                db "  --------------------------------------------------------------------------", RESET, 10, 0
msg_ontime      db GREEN, "On time", RESET, 10, 0
msg_overdue_a   db RED, "OVERDUE (", 0
msg_overdue_b   db " days)", RESET, 10, 0

; ---- Search / return ----
msg_ask_search  db "Borrower name to search: ", 0
msg_none_found  db YELLOW, "No loans found for that borrower.", RESET, 10, 0
msg_ask_slot    db "Enter loan number (1-10): ", 0
msg_ret_ok      db 10, GREEN, "Book returned successfully!", RESET, 10, "  Book         : ", 0
msg_ret_who     db 10, "  Borrower     : ", 0
msg_ret_late    db 10, "  Days overdue : ", 0
msg_ret_fine    db 10, "  Fine to pay  : ", 0

; ---- Sort ----
msg_sorted      db 10, GREEN, "Loans sorted by due date (earliest first):", RESET, 10, 0

; ---- Advance calendar ----
msg_adv_prompt  db "Advance the calendar by how many days (1-365)? ", 0
msg_adv_ok      db GREEN, "Calendar updated. New day: ", RESET, 0

; ---- Colour theme: every menu option has its own colour and heading ----
;  `theme` holds the address of the colour string of the option in use.
;  It starts as "no colour" so the login and error pauses stay plain.
;  Both tables are indexed by the menu number, just like menu_table.
theme           dd msg_col_reset
col_opt0        db OPT0_COL, 0
col_opt1        db OPT1_COL, 0
col_opt2        db OPT2_COL, 0
col_opt3        db OPT3_COL, 0
col_opt4        db OPT4_COL, 0
col_opt5        db OPT5_COL, 0
col_opt6        db OPT6_COL, 0
col_opt7        db OPT7_COL, 0
option_colors   dd col_opt0, col_opt1, col_opt2, col_opt3, col_opt4, col_opt5, col_opt6, col_opt7

ttl_1           db "══ VIEW CATALOGUE ══", 0
ttl_2           db "══ CHECK OUT A BOOK ══", 0
ttl_3           db "══ ACTIVE LOANS ══", 0
ttl_4           db "══ SEARCH LOANS ══", 0
ttl_5           db "══ RETURN A BOOK ══", 0
ttl_6           db "══ SORT LOANS BY DUE DATE ══", 0
ttl_7           db "══ ADVANCE CALENDAR ══", 0
option_titles   dd 0, ttl_1, ttl_2, ttl_3, ttl_4, ttl_5, ttl_6, ttl_7

;  Width of each option's screen, so its title can be centred above it.
;  52 = catalogue table, 78 = loans table, 48 = advance-calendar prompt.
option_widths   dd 0, 52, 52, 78, 78, 78, 78, 48

; ---- Jump table (indirect jump dispatcher) ----
;  Index = the menu number. Each entry holds the ADDRESS of a handler.
menu_table      dd do_exit          ; 0 = Exit
                dd do_catalogue     ; 1 = View catalogue
                dd do_checkout      ; 2 = Check out
                dd do_loans         ; 3 = View loans
                dd do_search        ; 4 = Search
                dd do_return        ; 5 = Return
                dd do_sort          ; 6 = Sort
                dd do_advance       ; 7 = Advance calendar

; ==============================================================================
;  BSS SECTION  - uninitialised memory (reserved space, filled with 0 at start)
; ==============================================================================
section .bss
input_buf       resb INPUT_MAX      ; holds whatever the user types
name_buf        resb INPUT_MAX      ; a validated borrower name
num_buf         resb 12             ; scratch space for number -> text
char_byte       resb 1              ; one character read from the keyboard
loans           resb LOAN_SIZE * MAX_LOANS   ; the loan table (10 records)
tmp_book        resd 1              ; working variables for the handlers
tmp_slot        resd 1
tmp_period      resd 1
tmp_fine        resd 1

; ==============================================================================
;  TEXT SECTION  - the program code
; ==============================================================================
section .text
global _start

; ------------------------------------------------------------------------------
;  _start : program entry point
; ------------------------------------------------------------------------------
_start:
    PRINT msg_title
    call do_login               ; returns only if PIN is correct
    jmp  main_menu              ; unconditional jump into the menu loop

; ------------------------------------------------------------------------------
;  do_login : ask for the PIN, 3 attempts, then lock the system
;  Loop idea: EDI counts attempts remaining; reaches 0 -> locked.
; ------------------------------------------------------------------------------
do_login:
    mov  edi, MAX_ATTEMPTS      ; attempts remaining
.try_again:
    PRINT msg_pin_prompt
    READ  input_buf

    push pin_correct            ; argument 2
    push input_buf              ; argument 1
    call str_compare
    add  esp, 8
    cmp  eax, 0                 ; 0 means the strings are identical
    je   .success

    sub  edi, 1                 ; one fewer attempt
    cmp  edi, 0
    je   .locked                ; no attempts left
    PRINT msg_wrong_pin
    PRINT_INT edi
    PRINT msg_newline
    jmp  .try_again             ; LOOP back for another try

.locked:
    PRINT msg_locked
    jmp  exit_program

.success:
    PRINT msg_login_ok
    call pause
    ret

; ------------------------------------------------------------------------------
;  main_menu : the heart of the program. Shows the menu, validates the choice,
;  then jumps to the handler using the jump table. Handlers jump back here.
; ------------------------------------------------------------------------------
main_menu:
    mov  dword [theme], msg_col_reset   ; menu and its errors use no option colour
    PRINT msg_menu_top
    PRINT_INT [today]
    PRINT msg_menu_body
    READ  input_buf

    push input_buf
    call str_to_int             ; EAX = number, or -1 if not a valid number
    add  esp, 4

    cmp  eax, 0
    jl   .invalid               ; negative (-1) means not a number
    cmp  eax, MENU_ITEMS
    jae  .invalid               ; 8 or more is out of range

    mov  ebx, eax               ; EBX = chosen option (procedures keep EBX safe)
    mov  eax, [option_colors + ebx*4]
    mov  [theme], eax           ; remember this option's colour
    cmp  ebx, 0
    je   .go                    ; Exit needs no heading
    PRINT msg_newline
    PRINT [theme]               ; coloured heading for the chosen feature
    push dword [option_widths + ebx*4]
    push dword [option_titles + ebx*4]
    call print_centered         ; title in the middle of the screen width
    add  esp, 8
    PRINT msg_col_reset
    PRINT msg_newline
.go:
    jmp  [menu_table + ebx*4]   ; INDIRECT JUMP: go to the chosen handler

.invalid:
    PRINT msg_invalid
    call pause
    jmp  main_menu

; ==============================================================================
;  MENU HANDLERS
;  Each one pauses ("Press ENTER") and then jumps back to main_menu.
; ==============================================================================

; ---- 1. View catalogue ----
do_catalogue:
    call show_catalogue
    call pause
    jmp  main_menu

; ---- 2. Check out a book ----
do_checkout:
    call show_catalogue
    ASK_NUMBER msg_ask_book, 1, NUM_BOOKS
    cmp  eax, -1
    je   .finish
    sub  eax, 1                         ; menu number (1-5) -> index (0-4)
    mov  [tmp_book], eax

    cmp  dword [book_stock + eax*4], 0  ; any copies left?
    jg   .have_stock
    PRINT msg_no_stock
    jmp  .finish

.have_stock:
    call find_free_slot                 ; EAX = free record number or -1
    cmp  eax, -1
    jne  .got_slot
    PRINT msg_table_full
    jmp  .finish

.got_slot:
    mov  [tmp_slot], eax
    ASK_NAME msg_ask_name, name_buf
    cmp  eax, 0
    je   .finish

    push name_buf
    call count_loans_for                ; how many books does this person have?
    add  esp, 4
    cmp  eax, MAX_PER_BORROWER
    jb   .under_limit
    PRINT msg_limit
    jmp  .finish

.under_limit:
    ASK_NUMBER msg_ask_days, 1, MAX_PERIOD
    cmp  eax, -1
    je   .finish
    mov  [tmp_period], eax

    ; ---- fill in the loan record ----
    push dword [tmp_slot]
    call loan_ptr
    add  esp, 4
    mov  esi, eax                       ; ESI = address of the new record
    mov  dword [esi + OFF_ACTIVE], 1
    mov  eax, [tmp_book]
    mov  [esi + OFF_BOOK], eax
    mov  eax, [today]
    mov  [esi + OFF_OUT], eax           ; checkout day = today
    add  eax, [tmp_period]              ; ADD: due day = today + loan period
    mov  [esi + OFF_DUE], eax
    lea  eax, [esi + OFF_NAME]
    push name_buf
    push eax
    call str_copy                       ; copy the name into the record
    add  esp, 8

    ; ---- update stock ----
    mov  ebx, [tmp_book]
    sub  dword [book_stock + ebx*4], 1  ; SUB: one fewer copy on the shelf

    PRINT msg_co_ok
    mov  eax, [book_titles + ebx*4]
    PRINT eax
    PRINT msg_co_to
    PRINT name_buf
    PRINT msg_co_due
    PRINT_INT [esi + OFF_DUE]
    PRINT msg_newline
.finish:
    call pause
    jmp  main_menu

; ---- 3. View active loans ----
do_loans:
    push dword 0                        ; 0 = no filter, show everyone
    call show_loans_table
    add  esp, 4
    cmp  eax, 0
    jne  .finish
    PRINT msg_no_loans
.finish:
    call pause
    jmp  main_menu

; ---- 4. Search loans by borrower ----
do_search:
    ASK_NAME msg_ask_search, name_buf
    cmp  eax, 0
    je   .finish
    push name_buf                       ; filter = the typed name
    call show_loans_table
    add  esp, 4
    cmp  eax, 0
    jne  .finish
    PRINT msg_none_found
.finish:
    call pause
    jmp  main_menu

; ---- 5. Return a book (calculates the fine) ----
do_return:
    push dword 0
    call show_loans_table
    add  esp, 4
    cmp  eax, 0
    jne  .have_loans
    PRINT msg_no_loans
    jmp  .finish

.have_loans:
    PRINT msg_newline
    ASK_NUMBER msg_ask_slot, 1, MAX_LOANS
    cmp  eax, -1
    je   .finish
    sub  eax, 1
    mov  [tmp_slot], eax
    push eax
    call loan_ptr
    add  esp, 4
    mov  esi, eax                       ; ESI = the loan record
    cmp  dword [esi + OFF_ACTIVE], 0
    jne  .is_active
    PRINT msg_empty_slot
    jmp  .finish

.is_active:
    ; days overdue = today - due day (but never negative)
    xor  edi, edi                       ; EDI = days overdue (assume 0)
    mov  eax, [today]
    cmp  eax, [esi + OFF_DUE]
    jbe  .not_late
    sub  eax, [esi + OFF_DUE]           ; SUB: how many days late
    mov  edi, eax
.not_late:
    push edi
    call calc_fine                      ; EAX = fine in sen
    add  esp, 4
    mov  [tmp_fine], eax

    ; ---- show the receipt BEFORE the record is wiped ----
    PRINT msg_ret_ok
    mov  ebx, [esi + OFF_BOOK]
    mov  eax, [book_titles + ebx*4]
    PRINT eax
    PRINT msg_ret_who
    lea  eax, [esi + OFF_NAME]
    PRINT eax
    PRINT msg_ret_late
    PRINT_INT edi
    PRINT msg_ret_fine
    cmp  dword [tmp_fine], 0
    je   .no_fine_colour
    PRINT msg_col_red
.no_fine_colour:
    PRINT_MONEY [tmp_fine]
    PRINT msg_col_reset
    PRINT msg_newline

    ; ---- update stock and free the record ----
    add  dword [book_stock + ebx*4], 1  ; ADD: copy is back on the shelf
    push dword LOAN_SIZE
    push esi
    call mem_zero                       ; wipe the record (loop of zero bytes)
    add  esp, 8
.finish:
    call pause
    jmp  main_menu

; ---- 6. Sort loans by due date ----
do_sort:
    call sort_loans
    PRINT msg_sorted
    push dword 0
    call show_loans_table
    add  esp, 4
    cmp  eax, 0
    jne  .finish
    PRINT msg_no_loans
.finish:
    call pause
    jmp  main_menu

; ---- 7. Advance calendar ----
do_advance:
    ASK_NUMBER msg_adv_prompt, 1, 365
    cmp  eax, -1
    je   .finish
    add  [today], eax                   ; ADD: move the calendar forward
    PRINT msg_adv_ok
    PRINT_INT [today]
    PRINT msg_newline
.finish:
    call pause
    jmp  main_menu

; ---- 0. Exit ----
do_exit:
    PRINT msg_bye
    jmp  exit_program

; ------------------------------------------------------------------------------
;  exit_program : ask Linux to end the process (exit code 0)
; ------------------------------------------------------------------------------
exit_program:
    mov  eax, SYS_EXIT
    xor  ebx, ebx               ; XOR with itself = fast way to set EBX to 0
    int  0x80

; ==============================================================================
;  LIBRARY PROCEDURES  (these know about books and loans)
; ==============================================================================

; ------------------------------------------------------------------------------
;  show_catalogue : prints the table of books with copies available / owned
; ------------------------------------------------------------------------------
show_catalogue:
    push ecx
    PRINT [theme]                       ; header uses this option's colour
    PRINT msg_cat_header
    xor  ecx, ecx                       ; ECX = book index
.book_loop:
    cmp  ecx, NUM_BOOKS
    jae  .done
    PRINT msg_indent
    lea  eax, [ecx + 1]                 ; display numbers start at 1
    PRINT_INT_PAD eax, 4
    mov  eax, [book_titles + ecx*4]
    PRINT_PADDED eax, 34
    cmp  dword [book_stock + ecx*4], 0
    je   .none_left
    PRINT msg_col_green
    jmp  .show_count
.none_left:
    PRINT msg_col_red
.show_count:
    PRINT_INT [book_stock + ecx*4]
    PRINT msg_slash
    PRINT_INT [book_total + ecx*4]
    PRINT msg_col_reset
    PRINT msg_newline
    inc  ecx
    jmp  .book_loop
.done:
    pop  ecx
    ret

; ------------------------------------------------------------------------------
;  loan_ptr(record_number)  ->  EAX = address of that record in the loan table
;  address = loans + record_number * LOAN_SIZE
; ------------------------------------------------------------------------------
loan_ptr:
    push ebp
    mov  ebp, esp
    mov  eax, [ebp + 8]
    imul eax, eax, LOAN_SIZE
    add  eax, loans
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  find_free_slot()  ->  EAX = number of the first unused record, or -1 if full
; ------------------------------------------------------------------------------
find_free_slot:
    push ecx
    push esi
    xor  ecx, ecx
.search:
    cmp  ecx, MAX_LOANS
    jae  .full
    push ecx
    call loan_ptr
    add  esp, 4
    mov  esi, eax
    cmp  dword [esi + OFF_ACTIVE], 0
    je   .found
    inc  ecx
    jmp  .search
.found:
    mov  eax, ecx
    jmp  .done
.full:
    mov  eax, -1
.done:
    pop  esi
    pop  ecx
    ret

; ------------------------------------------------------------------------------
;  count_loans_for(name)  ->  EAX = active loans held by that name
;  The name comparison ignores upper/lower case.
; ------------------------------------------------------------------------------
count_loans_for:
    push ebp
    mov  ebp, esp
    push ebx
    push ecx
    push esi
    push edi
    xor  edi, edi                       ; EDI = how many found
    xor  ecx, ecx                       ; ECX = record number
.next_record:
    cmp  ecx, MAX_LOANS
    jae  .done
    push ecx
    call loan_ptr
    add  esp, 4
    mov  esi, eax
    cmp  dword [esi + OFF_ACTIVE], 0
    je   .skip
    lea  eax, [esi + OFF_NAME]
    push eax
    push dword [ebp + 8]
    call str_compare_ci
    add  esp, 8
    cmp  eax, 0
    jne  .skip                          ; different person
    inc  edi
.skip:
    inc  ecx
    jmp  .next_record
.done:
    mov  eax, edi
    pop  edi
    pop  esi
    pop  ecx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  calc_fine(days_overdue)  ->  EAX = fine in sen
;  Tiered fine built with a loop that adds one day's charge at a time:
;     days 1-7 : RM0.50 per day      day 8+ : RM1.00 per day      cap RM20.00
; ------------------------------------------------------------------------------
calc_fine:
    push ebp
    mov  ebp, esp
    push ebx
    push ecx
    mov  ecx, [ebp + 8]                 ; ECX = total days overdue
    xor  eax, eax                       ; EAX = fine so far
    mov  ebx, 1                         ; EBX = the day we are charging for
.day_loop:
    cmp  ebx, ecx
    ja   .done                          ; charged every late day already
    cmp  ebx, FINE_TIER_DAYS
    ja   .high_rate
    add  eax, FINE_RATE_LOW             ; early late days are cheaper
    jmp  .check_cap
.high_rate:
    add  eax, FINE_RATE_HIGH
.check_cap:
    cmp  eax, FINE_CAP
    jb   .next_day
    mov  eax, FINE_CAP                  ; never charge more than the cap
    jmp  .done
.next_day:
    inc  ebx
    jmp  .day_loop
.done:
    pop  ecx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  loan_matches(record_address, filter_name)  ->  EAX = 1 if the record should
;  be listed, otherwise 0.  filter_name = 0 means "list every active loan".
; ------------------------------------------------------------------------------
loan_matches:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    mov  esi, [ebp + 8]
    cmp  dword [esi + OFF_ACTIVE], 0
    je   .no                            ; free record: never listed
    mov  eax, [ebp + 12]
    cmp  eax, 0
    je   .yes                           ; no filter: list it
    lea  ebx, [esi + OFF_NAME]
    push ebx
    push eax
    call str_compare_ci
    add  esp, 8
    cmp  eax, 0
    je   .yes                           ; name matches
.no:
    xor  eax, eax
    jmp  .done
.yes:
    mov  eax, 1
.done:
    pop  esi
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  show_loans_table(filter_name)  ->  EAX = number of loans listed
;  Pass 1 counts the matches (so nothing is printed when there are none).
;  Pass 2 prints one table row per matching record.
; ------------------------------------------------------------------------------
show_loans_table:
    push ebp
    mov  ebp, esp
    push ebx
    push ecx
    push esi
    push edi

    ; ---- pass 1: count ----
    xor  edi, edi                       ; EDI = matches
    xor  ecx, ecx
.count_loop:
    cmp  ecx, MAX_LOANS
    jae  .counted
    push ecx
    call loan_ptr
    add  esp, 4
    push dword [ebp + 8]
    push eax
    call loan_matches
    add  esp, 8
    add  edi, eax                       ; add 0 or 1
    inc  ecx
    jmp  .count_loop
.counted:
    cmp  edi, 0
    je   .done                          ; nothing to show

    ; ---- pass 2: print ----
    PRINT [theme]                       ; header uses this option's colour
    PRINT msg_loan_header
    xor  ecx, ecx
.row_loop:
    cmp  ecx, MAX_LOANS
    jae  .done
    push ecx
    call loan_ptr
    add  esp, 4
    mov  esi, eax
    push dword [ebp + 8]
    push esi
    call loan_matches
    add  esp, 8
    cmp  eax, 0
    je   .next_row

    PRINT msg_indent
    lea  eax, [ecx + 1]                 ; show record number starting at 1
    PRINT_INT_PAD eax, 4
    lea  eax, [esi + OFF_NAME]
    PRINT_PADDED eax, 22
    mov  ebx, [esi + OFF_BOOK]
    mov  eax, [book_titles + ebx*4]
    PRINT_PADDED eax, 34
    PRINT_INT_PAD [esi + OFF_DUE], 6
    mov  eax, [today]
    cmp  eax, [esi + OFF_DUE]
    ja   .late
    PRINT msg_ontime
    jmp  .next_row
.late:
    PRINT msg_overdue_a
    mov  eax, [today]
    sub  eax, [esi + OFF_DUE]           ; SUB: days late
    PRINT_INT eax
    PRINT msg_overdue_b
.next_row:
    inc  ecx
    jmp  .row_loop

.done:
    mov  eax, edi                       ; return how many were listed
    pop  edi
    pop  esi
    pop  ecx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  loan_key(record_address)  ->  EAX = value to sort by
;  Active records sort by due day. Free records get the biggest possible
;  number so they sink to the bottom of the table.
; ------------------------------------------------------------------------------
loan_key:
    push ebp
    mov  ebp, esp
    push esi
    mov  esi, [ebp + 8]
    cmp  dword [esi + OFF_ACTIVE], 0
    jne  .active
    mov  eax, 0xFFFFFFFF
    jmp  .done
.active:
    mov  eax, [esi + OFF_DUE]
.done:
    pop  esi
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  swap_records(address1, address2)
;  Exchanges two whole loan records, one dword (4 bytes) at a time.
; ------------------------------------------------------------------------------
swap_records:
    push ebp
    mov  ebp, esp
    push ebx
    push ecx
    push esi
    push edi
    mov  esi, [ebp + 8]
    mov  edi, [ebp + 12]
    mov  ecx, LOAN_SIZE / 4             ; number of dwords in a record
.swap_loop:
    mov  eax, [esi]
    mov  ebx, [edi]
    mov  [esi], ebx
    mov  [edi], eax
    add  esi, 4
    add  edi, 4
    dec  ecx
    jnz  .swap_loop
    pop  edi
    pop  esi
    pop  ecx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  sort_loans : BUBBLE SORT of the loan table by due day (earliest first).
;  ECX = comparisons per pass (shrinks each pass), EBX = position in the pass.
;  Neighbouring records are swapped when the left one is due LATER.
; ------------------------------------------------------------------------------
sort_loans:
    push ebp
    mov  ebp, esp
    pusha
    mov  ecx, MAX_LOANS - 1
.outer:
    cmp  ecx, 0
    jle  .done
    xor  ebx, ebx
.inner:
    cmp  ebx, ecx
    jae  .next_pass
    push ebx
    call loan_ptr                       ; left record
    add  esp, 4
    mov  esi, eax
    lea  eax, [ebx + 1]
    push eax
    call loan_ptr                       ; right record
    add  esp, 4
    mov  edi, eax
    push esi
    call loan_key
    add  esp, 4
    mov  edx, eax                       ; EDX = key of left
    push edi
    call loan_key
    add  esp, 4                         ; EAX = key of right
    cmp  edx, eax
    jbe  .in_order
    push edi
    push esi
    call swap_records                   ; out of order: swap them
    add  esp, 8
.in_order:
    inc  ebx
    jmp  .inner
.next_pass:
    dec  ecx
    jmp  .outer
.done:
    popa
    pop  ebp
    ret

; ==============================================================================
;  INPUT / OUTPUT AND STRING PROCEDURES
; ==============================================================================

; ------------------------------------------------------------------------------
;  ask_number(prompt, min, max)  ->  EAX = the number, or -1 if invalid
;  Prints the prompt, reads a line and checks it is a number in [min, max].
; ------------------------------------------------------------------------------
ask_number:
    push ebp
    mov  ebp, esp
    PRINT [ebp + 8]                     ; the prompt text
    READ  input_buf
    push input_buf
    call str_to_int
    add  esp, 4
    cmp  eax, [ebp + 12]
    jl   .bad                           ; below minimum (also catches -1)
    cmp  eax, [ebp + 16]
    jg   .bad                           ; above maximum
    pop  ebp
    ret
.bad:
    PRINT msg_bad_number
    mov  eax, -1
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  ask_name(prompt, buffer)  ->  EAX = 1 if a valid name was stored in buffer,
;  otherwise 0.  Valid = 1 to 20 characters and not starting with a space.
; ------------------------------------------------------------------------------
ask_name:
    push ebp
    mov  ebp, esp
    push ebx
    PRINT [ebp + 8]
    READ  [ebp + 12]                    ; EAX = length typed
    mov  ebx, [ebp + 12]
    cmp  eax, 1
    jl   .bad                           ; empty
    cmp  eax, NAME_MAX
    jg   .bad                           ; too long
    cmp  byte [ebx], ' '
    je   .bad                           ; starts with a space
    mov  eax, 1
    pop  ebx
    pop  ebp
    ret
.bad:
    PRINT msg_bad_name
    xor  eax, eax
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  print_string(ptr)
;  Prints a zero-terminated string. A LOOP finds its length, then one
;  write system call prints the whole thing.
; ------------------------------------------------------------------------------
print_string:
    push ebp
    mov  ebp, esp
    pusha                       ; save ALL general registers
    mov  esi, [ebp + 8]         ; ESI = start of string
    mov  edi, esi               ; EDI walks along the string
.find_end:
    cmp  byte [edi], 0          ; reached the zero marker?
    je   .got_length
    inc  edi
    jmp  .find_end
.got_length:
    mov  edx, edi
    sub  edx, esi               ; SUB: length = end - start
    mov  ecx, esi               ; what to print
    mov  ebx, STDOUT
    mov  eax, SYS_WRITE
    int  0x80
    popa                        ; restore ALL general registers
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  str_length(ptr)  ->  EAX = number of characters before the zero marker
; ------------------------------------------------------------------------------
str_length:
    push ebp
    mov  ebp, esp
    push esi
    mov  esi, [ebp + 8]
    xor  eax, eax
.count:
    cmp  byte [esi + eax], 0
    je   .done
    inc  eax
    jmp  .count
.done:
    pop  esi
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  print_spaces(count)  -  prints that many spaces (nothing if count <= 0)
; ------------------------------------------------------------------------------
print_spaces:
    push ebp
    mov  ebp, esp
    push ecx
    mov  ecx, [ebp + 8]
.space_loop:
    cmp  ecx, 0
    jle  .done
    PRINT msg_space
    dec  ecx
    jmp  .space_loop
.done:
    pop  ecx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  print_padded(ptr, width)
;  Prints the text, then spaces so it always occupies `width` columns.
;  This is what keeps the table columns lined up.
; ------------------------------------------------------------------------------
print_padded:
    push ebp
    mov  ebp, esp
    push ebx
    push dword [ebp + 8]
    call print_string
    call str_length                     ; (pointer is still on the stack)
    add  esp, 4
    mov  ebx, [ebp + 12]
    sub  ebx, eax                       ; SUB: spaces needed = width - length
    push ebx
    call print_spaces
    add  esp, 4
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  str_display_len(ptr)  ->  EAX = number of characters shown on screen
;  Box characters such as '═' take 3 bytes in UTF-8 but only one column, so
;  continuation bytes (binary 10xxxxxx) are skipped when counting.
; ------------------------------------------------------------------------------
str_display_len:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    mov  esi, [ebp + 8]
    xor  eax, eax
.count:
    mov  bl, [esi]
    cmp  bl, 0
    je   .done
    and  bl, 0xC0
    cmp  bl, 0x80
    je   .skip                          ; continuation byte: same character
    inc  eax
.skip:
    inc  esi
    jmp  .count
.done:
    pop  esi
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  print_centered(ptr, width)
;  Prints (width - length) / 2 spaces, then the text, so it sits in the middle.
; ------------------------------------------------------------------------------
print_centered:
    push ebp
    mov  ebp, esp
    push ebx
    push dword [ebp + 8]
    call str_display_len
    add  esp, 4
    mov  ebx, [ebp + 12]
    sub  ebx, eax                       ; SUB: free columns = width - length
    sar  ebx, 1                         ; half of them go on the left
    push ebx
    call print_spaces
    add  esp, 4
    PRINT [ebp + 8]
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  int_to_str(value)  ->  EAX = address of the digits as text (in num_buf)
;  Converts an unsigned number with repeated DIV by 10. The remainder of each
;  division is the LAST digit, so the buffer is filled from right to left.
; ------------------------------------------------------------------------------
int_to_str:
    push ebp
    mov  ebp, esp
    push ebx
    push edx
    push edi
    mov  eax, [ebp + 8]         ; the number to convert
    mov  edi, num_buf + 11      ; point at the END of the buffer
    mov  byte [edi], 0          ; zero terminator
    mov  ebx, 10                ; divisor
.digit_loop:
    xor  edx, edx               ; DIV uses EDX:EAX, so EDX must be 0 first
    div  ebx                    ; EAX = quotient, EDX = remainder (a digit)
    add  dl, '0'                ; digit 0-9 -> ASCII '0'-'9'
    dec  edi                    ; move one place left
    mov  [edi], dl
    cmp  eax, 0                 ; anything left to convert?
    jne  .digit_loop
    mov  eax, edi               ; return pointer to the first digit
    pop  edi
    pop  edx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  print_int(value)  -  prints a number
; ------------------------------------------------------------------------------
print_int:
    push ebp
    mov  ebp, esp
    push dword [ebp + 8]
    call int_to_str
    add  esp, 4
    push eax
    call print_string
    add  esp, 4
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  print_int_pad(value, width)  -  prints a number then pads it to `width`
; ------------------------------------------------------------------------------
print_int_pad:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    push dword [ebp + 8]
    call int_to_str
    add  esp, 4
    mov  esi, eax
    push esi
    call print_string
    call str_length
    add  esp, 4
    mov  ebx, [ebp + 12]
    sub  ebx, eax
    push ebx
    call print_spaces
    add  esp, 4
    pop  esi
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  print_money(sen)  -  prints an amount such as 650 as "RM 6.50"
;  DIV by 100 gives the ringgit (quotient) and the sen (remainder).
; ------------------------------------------------------------------------------
print_money:
    push ebp
    mov  ebp, esp
    push ebx
    push edx
    push esi
    push edi
    mov  eax, [ebp + 8]
    xor  edx, edx
    mov  ebx, 100
    div  ebx                    ; EAX = ringgit, EDX = sen
    mov  edi, eax
    mov  esi, edx
    PRINT msg_rm
    PRINT_INT edi
    PRINT msg_dot
    cmp  esi, 10
    jae  .two_digits
    PRINT msg_zero              ; 5 sen must print as .05, not .5
.two_digits:
    PRINT_INT esi
    pop  edi
    pop  esi
    pop  edx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  str_to_int(ptr)  ->  EAX
;  Converts typed digits to a number. Returns -1 if the text is empty,
;  contains a non-digit, or is longer than 9 digits.
;  number = number*10 + digit   (repeated for each character)
; ------------------------------------------------------------------------------
str_to_int:
    push ebp
    mov  ebp, esp
    push ebx
    push ecx
    push esi
    mov  esi, [ebp + 8]
    xor  eax, eax               ; running total = 0
    xor  ecx, ecx               ; digit counter = 0
.next_char:
    movzx ebx, byte [esi]       ; load one character (zero-extended)
    cmp  ebx, 0
    je   .end_of_text
    cmp  ebx, '0'
    jb   .invalid               ; below '0' -> not a digit
    cmp  ebx, '9'
    ja   .invalid               ; above '9' -> not a digit
    sub  ebx, '0'               ; SUB: ASCII -> value 0-9
    lea  eax, [eax + eax*4]     ; total = total * 5
    add  eax, eax               ; total = total * 2  (so *10 overall)
    add  eax, ebx               ; ADD the new digit
    inc  esi
    inc  ecx
    cmp  ecx, 9
    ja   .invalid               ; too many digits
    jmp  .next_char
.end_of_text:
    cmp  ecx, 0
    je   .invalid               ; empty input
    jmp  .done
.invalid:
    mov  eax, -1
.done:
    pop  esi
    pop  ecx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  str_compare(ptr1, ptr2)  ->  EAX = 0 if equal, 1 if different
;  Exact comparison (case matters) - used for the PIN.
; ------------------------------------------------------------------------------
str_compare:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    push edi
    mov  esi, [ebp + 8]         ; first string
    mov  edi, [ebp + 12]        ; second string
.compare_loop:
    mov  al, [esi]
    mov  bl, [edi]
    cmp  al, bl
    jne  .different
    cmp  al, 0                  ; both ended at the same time -> equal
    je   .equal
    inc  esi
    inc  edi
    jmp  .compare_loop
.equal:
    xor  eax, eax
    jmp  .done
.different:
    mov  eax, 1
.done:
    pop  edi
    pop  esi
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  str_compare_ci(ptr1, ptr2)  ->  EAX = 0 if equal, 1 if different
;  Same as str_compare but "Ali" and "ALI" count as the same name.
;  A capital letter (A-Z) is turned into lower case by ADDing 32.
; ------------------------------------------------------------------------------
str_compare_ci:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    push edi
    mov  esi, [ebp + 8]
    mov  edi, [ebp + 12]
.compare_loop:
    mov  al, [esi]
    mov  bl, [edi]
    cmp  al, 'A'
    jb   .a_ready
    cmp  al, 'Z'
    ja   .a_ready
    add  al, 32                 ; make lower case
.a_ready:
    cmp  bl, 'A'
    jb   .b_ready
    cmp  bl, 'Z'
    ja   .b_ready
    add  bl, 32
.b_ready:
    cmp  al, bl
    jne  .different
    cmp  al, 0
    je   .equal
    inc  esi
    inc  edi
    jmp  .compare_loop
.equal:
    xor  eax, eax
    jmp  .done
.different:
    mov  eax, 1
.done:
    pop  edi
    pop  esi
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  str_copy(destination, source)
;  Copies characters (including the zero marker) one at a time.
; ------------------------------------------------------------------------------
str_copy:
    push ebp
    mov  ebp, esp
    push esi
    push edi
    mov  edi, [ebp + 8]         ; destination
    mov  esi, [ebp + 12]        ; source
.copy_loop:
    mov  al, [esi]
    mov  [edi], al
    inc  esi
    inc  edi
    cmp  al, 0                  ; copied the zero marker? then finished
    jne  .copy_loop
    pop  edi
    pop  esi
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  mem_zero(address, byte_count)  -  fills memory with zero bytes
; ------------------------------------------------------------------------------
mem_zero:
    push ebp
    mov  ebp, esp
    push ecx
    push edi
    mov  edi, [ebp + 8]
    mov  ecx, [ebp + 12]
.zero_loop:
    cmp  ecx, 0
    je   .done
    mov  byte [edi], 0
    inc  edi
    dec  ecx
    jmp  .zero_loop
.done:
    pop  edi
    pop  ecx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  read_input(buffer)  ->  EAX = number of characters typed
;  Reads ONE character at a time until the user presses ENTER, storing them in
;  the buffer and finishing with a zero terminator. Reading one character per
;  system call keeps the program correct even when text is pasted or piped in.
;  Characters beyond the buffer size are read but discarded, so they can never
;  overflow the buffer. If the input stream ends (Ctrl+D) the program exits.
; ------------------------------------------------------------------------------
read_input:
    push ebp
    mov  ebp, esp
    push ebx
    push ecx
    push edx
    push esi
    push edi
    mov  edi, [ebp + 8]         ; EDI = buffer address
    xor  esi, esi               ; ESI = characters stored so far
.read_char:
    mov  eax, SYS_READ
    mov  ebx, STDIN
    mov  ecx, char_byte
    mov  edx, 1                 ; just one character
    int  0x80
    cmp  eax, 1
    jne  .stream_ended          ; 0 = Ctrl+D, negative = error
    mov  al, [char_byte]
    cmp  al, 10                 ; ENTER?
    je   .terminate
    cmp  esi, INPUT_MAX - 1
    jae  .read_char             ; buffer full: discard this character
    mov  [edi + esi], al        ; store the character
    inc  esi
    jmp  .read_char             ; LOOP for the next character
.stream_ended:
    cmp  esi, 0
    jne  .terminate             ; had some text without ENTER: accept it
    PRINT msg_bye
    jmp  exit_program
.terminate:
    mov  byte [edi + esi], 0    ; zero terminator
    mov  eax, esi               ; return the length
    pop  edi
    pop  esi
    pop  edx
    pop  ecx
    pop  ebx
    pop  ebp
    ret

; ------------------------------------------------------------------------------
;  pause : "Press ENTER to continue" (in the current option's colour)
; ------------------------------------------------------------------------------
pause:
    PRINT [theme]               ; same colour as the option in use
    PRINT msg_pause
    READ  input_buf
    ret
