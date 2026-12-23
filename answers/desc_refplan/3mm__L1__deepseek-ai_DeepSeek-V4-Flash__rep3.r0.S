    .text
    .globl mm3

/* void mm3(long ni, long nj, long nk, long nl, long nm,
           double *E, const double *A, const double *B,
           double *F, const double *C, const double *D, double *G) */

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments */
    movq %rdi, %r12       /* ni */
    movq %rsi, %r13       /* nj */
    movq %rdx, %r14       /* nk */
    movq %rcx, %r15       /* nl */
    movq %r8,  %rbx       /* nm */
    movq %r9,  %rbp       /* E */

    /* fetch stack args */
    movq 8(%rsp),  %r8    /* A  */
    movq 16(%rsp), %r9    /* B  */
    movq 24(%rsp), %r10   /* F  */
    movq 32(%rsp), %r11   /* C  */
    movq 40(%rsp), %rdx   /* D  */
    movq 48(%rsp), %rcx   /* G  */

    /* save all in callee-saved regs for use */
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    pushq %rbp
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %rdx
    pushq %rcx

    /* ********** E = A * B ********** */
    /* ni, nk, nj */
    movq 0(%rsp), %rdi    /* ni */
    movq 16(%rsp), %rsi   /* nj */
    movq 8(%rsp), %rdx    /* nk */
    movq 32(%rsp), %r9    /* E */
    movq 40(%rsp), %r10   /* A */
    movq 48(%rsp), %r11   /* B */

    xorl %ebx, %ebx       /* i = 0 */
.L_E_i:
    cmpq %rdi, %rbx
    jge .L_E_done

    /* zero row */
    xorl %eax, %eax
    movq %rsi, %rcx       /* nj */
    movq %r9, %r13        /* row ptr */
    imulq %rsi, %rbx
    addq %rbx, %r13
    movq %r13, %r14
.L_E_zero:
    cmpq %rcx, %rax
    jge .L_E_zero_end
    movq $0, (%r14,%rax,8)
    incq %rax
    jmp .L_E_zero
.L_E_zero_end:
    /* restore i */
    movq %rax, %rcx
    movq %rbx, %rax
    xorl %edx, %edx
    movq %rsi, %rcx
    divq %rcx
    movq %rax, %rbx

    /* k = 0 */
    xorl %ebp, %ebp
.L_E_k:
    cmpq %rdx, %rbp
    jge .L_E_k_end

    /* compute A[i][k] */
    movq %r10, %rax
    imulq %rdx, %rbx      /* i*nk */
    addq %rbp, %rbx
    vbroadcastsd (%rax,%rbx,8), %ymm0
    /* restore i */
    movq %rbx, %rax
    xorl %edx, %edx
    movq %rdx, %rcx
    movq 16(%rsp), %rcx   /* nk */
    divq %rcx
    movq %rax, %rbx

    /* j-loop vector 4 */
    xorl %eax, %eax
    movq %rsi, %rcx
    andq $-4, %rcx
.L_E_j_vec:
    cmpq %rcx, %rax
    jge .L_E_j_tail
    movq %r11, %rdx
    imulq %rsi, %rbp
    addq %rax, %rbp
    vmovupd (%rdx,%rbp,8), %ymm1
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    movq %rbp, %rax      /* fix rax */
    subq %rsi, %rbp
    movq %rbp, %rax
    addq $4, %rax
    jmp .L_E_j_vec
.L_E_j_tail:
    movq %rsi, %rcx
.L_E_j_scalar:
    cmpq %rcx, %rax
    jge .L_E_j_end
    movq %r11, %rdx
    imulq %rsi, %rbp
    addq %rax, %rbp
    movsd (%rdx,%rbp,8), %xmm1
    vmovddup %xmm0, %xmm0
    mulsd %xmm1, %xmm0
    addsd (%r14,%rax,8), %xmm0
    movsd %xmm0, (%r14,%rax,8)
    movq %rbp, %rax
    subq %rsi, %rbp
    movq %rbp, %rax
    incq %rax
    jmp .L_E_j_scalar
.L_E_j_end:
    incq %rbp
    jmp .L_E_k

.L_E_k_end:
    incq %rbx
    jmp .L_E_i
.L_E_done:

    /* ********** F = C * D ********** */
    /* nj, nm, nl */
    movq 16(%rsp), %rdi   /* nj */
    movq 0(%rsp), %rdx    /* nm */
    movq 24(%rsp), %rsi   /* nl */
    movq 56(%rsp), %r9    /* F */
    movq 64(%rsp), %r10   /* C */
    movq 72(%rsp), %r11   /* D */

    xorl %ebx, %ebx
.L_F_i:
    cmpq %rdi, %rbx
    jge .L_F_done
    /* zero row */
    xorl %eax, %eax
    movq %rsi, %rcx
    movq %r9, %r13
    imulq %rsi, %rbx
    addq %rbx, %r13
    movq %r13, %r14
.L_F_zero:
    cmpq %rcx, %rax
    jge .L_F_zero_end
    movq $0, (%r14,%rax,8)
    incq %rax
    jmp .L_F_zero
.L_F_zero_end:
    /* recompute i */
    xorl %edx, %edx
    movq %rsi, %rcx
    divq %rcx
    movq %rax, %rbx

    xorl %ebp, %ebp
.L_F_k:
    cmpq %rdx, %rbp
    jge .L_F_k_end
    /* C[i][k] */
    movq %r10, %rax
    imulq %rdx, %rbx
    addq %rbp, %rbx
    vbroadcastsd (%rax,%rbx,8), %ymm0
    /* restore i */
    movq %rbx, %rax
    xorl %edx, %edx
    movq %rdx, %rcx
    movq 0(%rsp), %rcx   /* nm */
    divq %rcx
    movq %rax, %rbx

    xorl %eax, %eax
    movq %rsi, %rcx
    andq $-4, %rcx
.L_F_j_vec:
    cmpq %rcx, %rax
    jge .L_F_j_tail
    movq %r11, %rdx
    imulq %rsi, %rbp
    addq %rax, %rbp
    vmovupd (%rdx,%rbp,8), %ymm1
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    movq %rbp, %rax
    subq %rsi, %rbp
    movq %rbp, %rax
    addq $4, %rax
    jmp .L_F_j_vec
.L_F_j_tail:
    movq %rsi, %rcx
.L_F_j_scalar:
    cmpq %rcx, %rax
    jge .L_F_j_end
    movq %r11, %rdx
    imulq %rsi, %rbp
    addq %rax, %rbp
    movsd (%rdx,%rbp,8), %xmm1
    vmovddup %xmm0, %xmm0
    mulsd %xmm1, %xmm0
    addsd (%r14,%rax,8), %xmm0
    movsd %xmm0, (%r14,%rax,8)
    movq %rbp, %rax
    subq %rsi, %rbp
    movq %rbp, %rax
    incq %rax
    jmp .L_F_j_scalar
.L_F_j_end:
    incq %rbp
    jmp .L_F_k
.L_F_k_end:
    incq %rbx
    jmp .L_F_i
.L_F_done:

    /* ********** G = E * F ********** */
    /* ni, nj, nl */
    movq 0(%rsp), %rdi   /* ni */
    movq 16(%rsp), %rsi  /* nj */
    movq 24(%rsp), %rdx  /* nl */
    movq 80(%rsp), %r9   /* G */
    movq 32(%rsp), %r10  /* E */
    movq 56(%rsp), %r11  /* F */

    xorl %ebx, %ebx
.L_G_i:
    cmpq %rdi, %rbx
    jge .L_G_done
    xorl %eax, %eax
    movq %rsi, %rcx
    movq %r9, %r13
    imulq %rsi, %rbx
    addq %rbx, %r13
    movq %r13, %r14
.L_G_zero:
    cmpq %rcx, %rax
    jge .L_G_zero_end
    movq $0, (%r14,%rax,8)
    incq %rax
    jmp .L_G_zero
.L_G_zero_end:
    xorl %edx, %edx
    movq %rsi, %rcx
    divq %rcx
    movq %rax, %rbx

    xorl %ebp, %ebp
.L_G_k:
    cmpq %rdx, %rbp
    jge .L_G_k_end
    movq %r10, %rax
    imulq %rsi, %rbx
    addq %rbp, %rbx
    vbroadcastsd (%rax,%rbx,8), %ymm0
    movq %rbx, %rax
    xorl %edx, %edx
    movq %rdx, %rcx
    movq 16(%rsp), %rcx
    divq %rcx
    movq %rax, %rbx

    xorl %eax, %eax
    movq %rdx, %rcx
    andq $-4, %rcx
.L_G_j_vec:
    cmpq %rcx, %rax
    jge .L_G_j_tail
    movq %r11, %rdx
    imulq %rdx, %rbp
    addq %rax, %rbp
    vmovupd (%rdx,%rbp,8), %ymm1
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    movq %rbp, %rax
    subq %rdx, %rbp
    movq %rbp, %rax
    addq $4, %rax
    jmp .L_G_j_vec
.L_G_j_tail:
    movq %rdx, %rcx
.L_G_j_scalar:
    cmpq %rcx, %rax
    jge .L_G_j_end
    movq %r11, %rdx
    imulq %rdx, %rbp
    addq %rax, %rbp
    movsd (%rdx,%rbp,8), %xmm1
    vmovddup %xmm0, %xmm0
    mulsd %xmm1, %xmm0
    addsd (%r14,%rax,8), %xmm0
    movsd %xmm0, (%r14,%rax,8)
    movq %rbp, %rax
    subq %rdx, %rbp
    movq %rbp, %rax
    incq %rax
    jmp .L_G_j_scalar
.L_G_j_end:
    incq %rbp
    jmp .L_G_k
.L_G_k_end:
    incq %rbx
    jmp .L_G_i
.L_G_done:

    vzeroupper
    popq %rcx
    popq %rdx
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %rbp
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
