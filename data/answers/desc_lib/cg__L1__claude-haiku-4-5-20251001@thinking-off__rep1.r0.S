.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    mov %rdi, %r12        /* nx */
    mov %rsi, %r13        /* ny */
    mov %rdx, %r14        /* nz */
    mov %rcx, %r15        /* iters */
    mov %r8, %r10         /* b */
    mov %r9, %rbx         /* x */
    mov 24(%rbp), %r11    /* work */
    
    /* Calculate n = nx * ny * nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -16(%rbp)   /* save n */
    
    /* Return 0 for now - stub implementation */
    xorpd %xmm0, %xmm0
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
