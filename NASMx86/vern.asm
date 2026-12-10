; ============================================================================
;  VERN 1.0 - Vernam (XOR) file cipher
;  NASM, x86-64 Linux (raw syscalls, no libc)
;
;  Build:  nasm -f elf64 vern.asm -o vern.o && ld vern.o -o vern
;  Usage:  ./vern File.to.encrypt.or.decrypt Key.file [Position]
;
;  The file is XORed in place with bytes from the key file, starting at
;  byte offset Position (decimal, default 0) in the key. Running it again
;  with the same key and position restores the original.
; ============================================================================

BITS 64
default rel

%define SYS_READ    0
%define SYS_WRITE   1
%define SYS_OPEN    2
%define SYS_CLOSE   3
%define SYS_LSEEK   8
%define SYS_EXIT    60

%define O_RDONLY    0
%define O_RDWR      2
%define SEEK_SET    0
%define STDOUT      1
%define STDERR      2

%define EPERM       1
%define ENOENT      2
%define EINTR       4
%define EACCES      13
%define EISDIR      21
%define ENFILE      23
%define EMFILE      24
%define ENOTDIR     20

BUFSIZE equ 32767

; ---------------------------------------------------------------------------
section .data

hold_msg    db 'Working...',10
hold_len    equ $-hold_msg

help_msg    db 'V E R N 1.0',10
            db 'Usage: VERN File.to.encrypt.or.decrypt Key.file Position(optional)',10
help_len    equ $-help_msg

err2_msg    db 'Error: File not found',10
err2_len    equ $-err2_msg
err3_msg    db 'Error: Path not found',10
err3_len    equ $-err3_msg
err4_msg    db 'Error: Too many open files',10
err4_len    equ $-err4_msg
err5_msg    db 'Error: File could not be accessed',10
err5_len    equ $-err5_msg
errs_msg    db 'Warning: Less data in key than text. File partially encrypted',10
errs_len    equ $-errs_msg
errx_msg    db 'Unknown Error',10
errx_len    equ $-errx_msg

; ---------------------------------------------------------------------------
section .bss

textbuf     resb BUFSIZE
keybuf      resb BUFSIZE
text_fd     resq 1
key_fd      resq 1

; ---------------------------------------------------------------------------
section .text
global _start

_start:
    ; ---- Command line -----------------------------------------------------
    mov     rbx, [rsp]              ; argc
    cmp     rbx, 3                  ; need program, file and key
    jb      help

    mov     r12, [rsp+16]           ; argv[1] = text file
    mov     r13, [rsp+24]           ; argv[2] = key file
    xor     r14d, r14d              ; key position, default 0
    cmp     rbx, 4
    jb      .open
    mov     rsi, [rsp+32]           ; argv[3] = position
    call    parse_dec
    mov     r14, rax

    ; ---- Open files ------------------------------------------------------
.open:
    mov     rdi, r12
    mov     esi, O_RDWR
    xor     edx, edx
    mov     eax, SYS_OPEN
    syscall
    test    rax, rax
    js      error
    mov     [text_fd], rax

    mov     rdi, r13
    mov     esi, O_RDONLY
    xor     edx, edx
    mov     eax, SYS_OPEN
    syscall
    test    rax, rax
    js      error
    mov     [key_fd], rax

    ; ---- Position the key file pointer -----------------------------------
    mov     rdi, [key_fd]
    mov     rsi, r14
    mov     edx, SEEK_SET
    mov     eax, SYS_LSEEK
    syscall
    test    rax, rax
    js      error

    mov     edi, STDOUT
    lea     rsi, [hold_msg]
    mov     edx, hold_len
    call    print

    ; ---- Main loop: read, XOR, write back --------------------------------
    xor     r15d, r15d              ; r15 = offset of current chunk in text

.chunk:
    mov     rdi, [text_fd]
    lea     rsi, [textbuf]
    mov     edx, BUFSIZE
    call    read_full
    test    rax, rax
    jz      close_all               ; end of text file
    mov     rbx, rax                ; rbx = Len

    mov     rdi, [key_fd]
    lea     rsi, [keybuf]
    mov     rdx, rbx
    call    read_full

    xor     ebp, ebp                ; ebp = "last chunk" flag
    cmp     rax, rbx
    jae     .crypt

    ; Key is shorter than the text: warn, process what we have, then stop
    mov     rbx, rax
    mov     ebp, 1
    mov     edi, STDERR
    lea     rsi, [errs_msg]
    mov     edx, errs_len
    call    print
    test    rbx, rbx
    jz      close_all

.crypt:
    lea     rsi, [keybuf]
    lea     rdi, [textbuf]
    mov     rcx, rbx
.xor:
    mov     al, [rsi]
    xor     [rdi], al
    inc     rsi
    inc     rdi
    dec     rcx
    jnz     .xor

    ; Seek back to the start of this chunk and overwrite it
    mov     rdi, [text_fd]
    mov     rsi, r15
    mov     edx, SEEK_SET
    mov     eax, SYS_LSEEK
    syscall
    test    rax, rax
    js      error

    mov     rdi, [text_fd]
    lea     rsi, [textbuf]
    mov     rdx, rbx
    call    write_full

    add     r15, rbx
    test    ebp, ebp
    jz      .chunk

close_all:
    mov     rdi, [text_fd]
    mov     eax, SYS_CLOSE
    syscall
    test    rax, rax
    js      error

    mov     rdi, [key_fd]
    mov     eax, SYS_CLOSE
    syscall
    test    rax, rax
    js      error

    xor     edi, edi                ; exit(0)
exit:
    mov     eax, SYS_EXIT
    syscall

; ---------------------------------------------------------------------------
;  Error handler. Entered with rax = -errno (stack state irrelevant).
; ---------------------------------------------------------------------------
error:
    neg     rax
    cmp     rax, ENOENT
    je      .e2
    cmp     rax, ENOTDIR
    je      .e3
    cmp     rax, EMFILE
    je      .e4
    cmp     rax, ENFILE
    je      .e4
    cmp     rax, EACCES
    je      .e5
    cmp     rax, EPERM
    je      .e5
    cmp     rax, EISDIR
    je      .e5
    lea     rsi, [errx_msg]
    mov     edx, errx_len
    jmp     .out
.e2: lea    rsi, [err2_msg]
    mov     edx, err2_len
    jmp     .out
.e3: lea    rsi, [err3_msg]
    mov     edx, err3_len
    jmp     .out
.e4: lea    rsi, [err4_msg]
    mov     edx, err4_len
    jmp     .out
.e5: lea    rsi, [err5_msg]
    mov     edx, err5_len
.out:
    mov     edi, STDERR
    call    print
    mov     edi, 1
    jmp     exit

help:
    mov     edi, STDOUT
    lea     rsi, [help_msg]
    mov     edx, help_len
    call    print
    mov     edi, 1
    jmp     exit

; ---------------------------------------------------------------------------
;  print: rdi = fd, rsi = buffer, rdx = length
; ---------------------------------------------------------------------------
print:
    mov     eax, SYS_WRITE
    syscall
    ret

; ---------------------------------------------------------------------------
;  parse_dec: rsi -> NUL-terminated string. Returns rax = value.
;  Skips leading spaces; stops at the first non-digit.
; ---------------------------------------------------------------------------
parse_dec:
    xor     eax, eax
.skip:
    cmp     byte [rsi], ' '
    jne     .digit
    inc     rsi
    jmp     .skip
.digit:
    movzx   ecx, byte [rsi]
    sub     ecx, '0'
    cmp     ecx, 9
    ja      .done                   ; not '0'..'9' (unsigned trick)
    imul    rax, rax, 10
    add     rax, rcx
    inc     rsi
    jmp     .digit
.done:
    ret

; ---------------------------------------------------------------------------
;  read_full: rdi = fd, rsi = buffer, rdx = count
;  Reads until count bytes or EOF. Returns rax = bytes read.
; ---------------------------------------------------------------------------
read_full:
    xor     r8d, r8d                ; total
    mov     r9, rdx                 ; remaining
    mov     r10, rsi                ; write pointer
.again:
    test    r9, r9
    jz      .ok
    mov     rsi, r10
    mov     rdx, r9
    mov     eax, SYS_READ
    syscall
    cmp     rax, -EINTR
    je      .again
    test    rax, rax
    js      error
    jz      .ok                     ; EOF
    add     r8, rax
    add     r10, rax
    sub     r9, rax
    jmp     .again
.ok:
    mov     rax, r8
    ret

; ---------------------------------------------------------------------------
;  write_full: rdi = fd, rsi = buffer, rdx = count
; ---------------------------------------------------------------------------
write_full:
    mov     r9, rdx
    mov     r10, rsi
.again:
    test    r9, r9
    jz      .ok
    mov     rsi, r10
    mov     rdx, r9
    mov     eax, SYS_WRITE
    syscall
    cmp     rax, -EINTR
    je      .again
    test    rax, rax
    js      error
    add     r10, rax
    sub     r9, rax
    jmp     .again
.ok:
    ret
