.globl popcount
popcount:
    xorq %r8, %r8
    
.Lloop_i:
    cmpq %r8, %rdi
    jge .Ldone
    
    movq (%rsi, %r8, 8), %r9
    xorq %r10, %r10
    
.Lwhile_loop:
    testq %r9, %r9
    jz .Lwhile_done
    
    movq %r9, %r11
    subq $1, %r11
    andq %r11, %r9
    incq %r10
    
    jmp .Lwhile_loop
    
.Lwhile_done:
    movq %r10, (%rdx, %r8, 8)
    incq %r8
    jmp .Lloop_i
    
.Ldone:
    ret
