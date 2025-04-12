section .text
global _start

_start:

cmp dword [esp], 2          ; make sure we have 2 args on the stack
jne exit

mov ecx, [esp+4*2]          ; get starting address of arg 1, skip arg 0
mov edx, [esp+4*4]          ; get starting address of env var 1 after the null bytes
sub edx, ecx                ; subtract to get the arg 1 length and store in edx

mov byte ecx[edx-1], 0ah    ; overwrite the null terminator with a newline

; ecx is pointer to string, edx is length of string, both are set above
mov eax, 4                  ; write
mov ebx, 1                  ; stdout
int 80h

exit:
mov eax, 1                  ; exit
xor ebx, ebx                ; code 0
int 80h
