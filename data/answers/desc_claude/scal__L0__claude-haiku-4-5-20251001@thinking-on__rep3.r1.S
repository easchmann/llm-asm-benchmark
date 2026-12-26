.text
.globl scal
scal:
    testq %rdi, %rdi
    jle .done
    
    shufpd $0, %xmm0, %xmm0
    
    xorq %r8, %r8
    
.loop:
    cmpq %r8, %rdi
    jle .done
    
    movq %r8, %rax
    addq $2, %rax
    cmpq %rax, %rdi
    jl .handle_last
    
    movupd (%rsi,%r8,8), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%rsi,%r8,8)
    
    addq $2, %r8
    jmp .loop
    
.handle_last:
    movsd (%rsi,%r8,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%r8,8)
    
    addq $1, %r8
    jmp .loop
    
.done:
    ret
