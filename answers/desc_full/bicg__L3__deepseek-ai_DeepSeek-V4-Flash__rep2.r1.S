    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * rdi = m
     * rsi = n
     * rdx = A
     * rcx = s
     * r8  = q
     * r9  = p
     * 8(%rsp) = r (after pushes, since we pushed 6 regs)
     */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* s */
    movq    %r8,  %rbx        /* q */
    movq    %r9,  %rbp        /* p */
    movq    8(%rsp), %r10     /* r - correct offset after 6 pushes */

    /* Compute s = A^T * r, length m */
    xorq    %r11, %r11        /* i = 0 */
.L_s_outer:
    vxorpd  %xmm0, %xmm0, %xmm0    /* sum = 0.0 */
    xorq    %rax, %rax              /* j = 0 */
.L_s_inner:
    /* addr = A + (j*m + i)*8 */
    movq    %r12, %rdx              /* m */
    imulq   %rax, %rdx              /* j*m */
    addq    %r11, %rdx              /* j*m + i */
    leaq    (%r14,%rdx,8), %rdx     /* A[j*m+i] */
    movsd   (%rdx), %xmm1           /* A[j*m+i] */
    leaq    (%r10,%rax,8), %rdx     /* r[j] */
    movsd   (%rdx), %xmm2           /* r[j] */
    mulsd   %xmm2, %xmm1            /* A[j*m+i] * r[j] */
    addsd   %xmm1, %xmm0            /* sum += */
    incq    %rax
    cmpq    %r13, %rax
    jl      .L_s_inner
    /* store s[i] */
    leaq    (%r15,%r11,8), %rdx
    movsd   %xmm0, (%rdx)
    incq    %r11
    cmpq    %r12, %r11
    jl      .L_s_outer

    /* Compute q = A * p, length n */
    xorq    %r11, %r11              /* j = 0 */
.L_q_outer:
    vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0.0 */
    xorq    %rax, %rax              /* i = 0 */
.L_q_inner:
    /* addr = A + (j*m + i)*8 */
    movq    %r12, %rdx              /* m */
    imulq   %r11, %rdx              /* j*m */
    addq    %rax, %rdx              /* j*m + i */
    leaq    (%r14,%rdx,8), %rdx     /* A[j*m+i] */
    movsd   (%rdx), %xmm1           /* A[j*m+i] */
    leaq    (%rbp,%rax,8), %rdx     /* p[i] */
    movsd   (%rdx), %xmm2           /* p[i] */
    mulsd   %xmm2, %xmm1            /* A[j*m+i] * p[i] */
    addsd   %xmm1, %xmm0            /* sum += */
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_q_inner
    /* store q[j] */
    leaq    (%rbx,%r11,8), %rdx
    movsd   %xmm0, (%rdx)
    incq    %r11
    cmpq    %r13, %r11
    jl      .L_q_outer

    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   bicg, .-bicg
