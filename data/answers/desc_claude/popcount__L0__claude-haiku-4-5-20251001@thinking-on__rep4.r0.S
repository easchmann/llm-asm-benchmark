.globl popcount
popcount:
    xor %r8, %r8
    
.Lloop_i:
    cmp %r8, %rdi
    jge .Ldone
    
    mov (%rsi, %r8, 8), %r9
    xor %r10, %r10
    
.Lwhile_loop:
    test %r9, %r9
    jz .Lwhile_done
    
    mov %r9, %r11
    sub $1, %r11
    and %r11, %r9
    inc %r10
    
    jmp .Lwhile_loop
    
.Lwhile_done:
    mov %r10, (%rdx, %r8, 8)
    inc %r8
    jmp .Lloop_i
    
.Ldone:
    ret
