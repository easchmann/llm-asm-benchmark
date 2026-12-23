.globl syrk
syrk:
    pushq %r12
    subq $16, %rsp
    
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    
    testq %rdi, %rdi
    jz .return
    testq %rsi, %rsi
    jz .return
    
    xorq %r8, %r8
.loop_i:
    cmpq %rdi, %r8
    jge .return
    
    xorq %r9, %r9
.loop_j:
    cmpq %r8, %r9
    jg .next_i
    
    movq %r8, %r10
    imulq %rsi, %r10
    leaq (%rcx, %r10, 8), %r10
    
    movq %r9, %r11
    imulq %rsi, %r11
    leaq (%rcx, %r11, 8), %r11
    
    xorpd %xmm2, %xmm2
    xorq %r12, %r12
.loop_k:
    cmpq %rsi, %r12
    jge .k_end
    
    movsd (%r10, %r12, 8), %xmm3
    mulsd (%r11, %r12, 8), %xmm3
    addsd %xmm3, %xmm2
    
    incq %r12
    jmp .loop_k
    
.k_end:
    movq %r8, %r10
    imulq %rdi, %r10
    addq %r9, %r10
    leaq (%rdx, %r10, 8), %r10
    
    movsd (%r10), %xmm3
    movsd 8(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    
    movsd (%rsp), %xmm4
    mulsd %xmm4, %xmm2
    
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10)
    
    incq %r9
    jmp .loop_j
    
.next_i:
    incq %r8
    jmp .loop_i
    
.return:
    addq $16, %rsp
    popq %r12
    ret
