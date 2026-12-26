.globl dot
dot:
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    xor %rax, %rax
    
.loop:
    lea 4(%rax), %rcx
    cmp %rcx, %rdi
    jl .finish
    
    movsd (%rsi, %rax, 8), %xmm4
    mulsd (%rdx, %rax, 8), %xmm4
    addsd %xmm4, %xmm0
    
    movsd 8(%rsi, %rax, 8), %xmm4
    mulsd 8(%rdx, %rax, 8), %xmm4
    addsd %xmm4, %xmm1
    
    movsd 16(%rsi, %rax, 8), %xmm4
    mulsd 16(%rdx, %rax, 8), %xmm4
    addsd %xmm4, %xmm2
    
    movsd 24(%rsi, %rax, 8), %xmm4
    mulsd 24(%rdx, %rax, 8), %xmm4
    addsd %xmm4, %xmm3
    
    add $4, %rax
    jmp .loop
    
.finish:
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    
.remainder:
    cmp %rax, %rdi
    jle .return
    
    movsd (%rsi, %rax, 8), %xmm4
    mulsd (%rdx, %rax, 8), %xmm4
    addsd %xmm4, %xmm0
    
    inc %rax
    jmp .remainder
    
.return:
    ret
