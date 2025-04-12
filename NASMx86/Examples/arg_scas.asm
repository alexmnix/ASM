section .text
global _start

_start:

cmp dword [esp], 2       ; make sure we have two args on the stack
jne exit                 ; if not then exit

mov ecx, -1              ; set ecx to max
xor eax, eax             ; set eax to null
mov edi, [esp+4*2]       ; point edi to arg[1]
repne scasb              ; scan edi for eax & dec ecx
not ecx                  ; flip ecx counter

mov byte [edi-1], 0ah    ; overwrite null terminator with a newline

mov edx, ecx             ; move length of string
mov ecx, [esp+4*2]       ; move pointer to string
mov eax, 4               ; system call number (sys_write)
mov ebx, 1               ; file handle (stdout)
int 80h                  ; call kernel

exit:
mov eax, 1               ; system call number (sys_exit)
xor ebx, ebx             ; exit code 0
int 80h                  ; call kernel
