.text
.globl popcount
popcount:
    xorq %rcx, %rcx
    
.loop:
    cmpq %rcx, %rdi
    jge .done
    
    movq (%rsi, %rcx, 8), %rax
    popcntq %rax, %rax
    movq %rax, (%rdx, %rcx, 8)
    
    incq %rcx
    jmp .loop
    
.done:
    ret
