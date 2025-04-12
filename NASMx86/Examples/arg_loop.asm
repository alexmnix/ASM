section .text
global _start

_start:

cmp dword [esp], 2       ; make sure we have two args on the stack
jne exit                 ; if not then exit

mov ecx, [esp+4*2]       ; move pointer to string
mov edx, -1              ; set strlen to -1 since we'll increment it

getlen:
inc edx                  ; increment counter
cmp byte [ecx+edx], 0    ; check for null
jnz getlen               ; loop if null not found

mov byte [ecx+edx], 0ah  ; overwrite the null terminator with a newline

inc edx                  ; increment for the newline
mov eax, 4               ; system call number (sys_write)
mov ebx, 1               ; file handle (stdout)
int 80h                  ; call kernel

exit:
mov eax, 1               ; system call number (sys_exit)
xor ebx, ebx             ; exit code 0
int 80h                  ; call kernel
