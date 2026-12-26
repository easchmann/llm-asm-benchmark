.globl syrk
syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    xorq %r12, %r12
    
.loop_i:
    cmpq %rdi, %r12
    jge .done
    
    xorq %r13, %r13
    
.loop_j:
    cmpq %r12, %r13
    jg .next_i
    
    movq %r12, %rax
    imulq %rdi, %rax
    addq %r13, %rax
    
    movsd (%rdx,%rax,8), %xmm2
    
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    
    movq %r12, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r14
    
    movq %r13, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r15
    
    xorpd %xmm4, %xmm4
    xorq %rax, %rax
    
.dot_loop:
    cmpq %rsi, %rax
    jge .dot_done
    
    movsd (%r14,%rax,8), %xmm5
    movsd (%r15,%rax,8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %rax
    jmp .dot_loop
    
.dot_done:
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    
    addsd %xmm5, %xmm3
    
    movq %r12, %rax
    imulq %rdi, %rax
    addq %r13, %rax
    movsd %xmm3, (%rdx,%rax,8)
    
    incq %r13
    jmp .loop_j
    
.next_i:
    incq %r12
    jmp .loop_i
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
