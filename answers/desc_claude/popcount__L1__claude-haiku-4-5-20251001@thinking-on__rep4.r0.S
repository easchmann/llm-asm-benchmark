.globl popcount
popcount:
    xorq %rcx, %rcx
    
.L_loop:
    cmpq %rcx, %rdi
    jle .L_done
    
    movq (%rsi, %rcx, 8), %rax
    popcntq %rax, %rax
    movq %rax, (%rdx, %rcx, 8)
    
    incq %rcx
    jmp .L_loop
    
.L_done:
    ret
