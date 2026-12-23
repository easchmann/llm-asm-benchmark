/*
 * mm3: Computes three matrix products:
 *   E = A*B   (ni x nk * nk x nj)
 *   F = C*D   (nj x nm * nm x nl)
 *   G = E*F   (ni x nj * nj x nl)
 * All matrices are row-major double arrays.
 *
 * Uses scalar SSE2 instructions; correct for arbitrary positive dimensions.
 */

    .text
    .globl mm3
mm3:
    /* Save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Allocate stack space for local copies of arguments */
    subq $96, %rsp

    /* Store integer sizes */
    movq %rdi, -8(%rbp)   /* ni */
    movq %rsi, -16(%rbp)  /* nj */
    movq %rdx, -24(%rbp)  /* nk */
    movq %rcx, -32(%rbp)  /* nl */
    movq %r8, -40(%rbp)   /* nm */

    /* Store pointer arguments */
    movq %r9, -48(%rbp)        /* E */
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)       /* A */
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)       /* B */
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)       /* F */
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)       /* C */
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)       /* D */
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)       /* G */

    /************************ E = A*B ************************/
    movq -8(%rbp), %rax    /* ni */
    movq -16(%rbp), %rbx   /* nj */
    movq -24(%rbp), %rcx   /* nk */

    xorl %r8d, %r8d        /* i = 0 */
.L_E_i:
    cmpq %rax, %r8
    jge .L_E_end_i
    xorl %r9d, %r9d        /* j = 0 */
.L_E_j:
    cmpq %rbx, %r9
    jge .L_E_end_j
    xorpd %xmm0, %xmm0     /* sum = 0.0 */
    xorl %r10d, %r10d      /* k = 0 */

.L_E_k:
    cmpq %rcx, %r10
    jge .L_E_end_k
    /* Load A[i*nk + k] */
    movq -56(%rbp), %rdx
    movq %r8, %rsi
    imulq %rcx, %rsi
    addq %r10, %rsi
    shlq $3, %rsi
    movsd (%rdx,%rsi), %xmm1

    /* Load B[k*nj + j] */
    movq -64(%rbp), %rdx
    movq %r10, %rsi
    imulq %rbx, %rsi
    addq %r9, %rsi
    shlq $3, %rsi
    movsd (%rdx,%rsi), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .L_E_k
.L_E_end_k:

    /* Store E[i*nj + j] = sum */
    movq -48(%rbp), %rdx
    movq %r8, %rsi
    imulq %rbx, %rsi
    addq %r9, %rsi
    shlq $3, %rsi
    movsd %xmm0, (%rdx,%rsi)

    incq %r9
    jmp .L_E_j
.L_E_end_j:
    incq %r8
    jmp .L_E_i
.L_E_end_i:

    /************************ F = C*D ************************/
    movq -16(%rbp), %rax   /* nj */
    movq -40(%rbp), %rbx   /* nm */
    movq -32(%rbp), %rcx   /* nl */

    xorl %r8d, %r8d        /* i = 0 (row of C, also row of F) */
.L_F_i:
    cmpq %rax, %r8
    jge .L_F_end_i
    xorl %r9d, %r9d        /* j = 0 (column of D, also column of F) */
.L_F_j:
    cmpq %rcx, %r9
    jge .L_F_end_j
    xorpd %xmm0, %xmm0
    xorl %r10d, %r10d      /* k = 0 */

.L_F_k:
    cmpq %rbx, %r10
    jge .L_F_end_k
    /* Load C[i*nm + k] */
    movq -80(%rbp), %rdx
    movq %r8, %rsi
    imulq %rbx, %rsi
    addq %r10, %rsi
    shlq $3, %rsi
    movsd (%rdx,%rsi), %xmm1

    /* Load D[k*nl + j] */
    movq -88(%rbp), %rdx
    movq %r10, %rsi
    imulq %rcx, %rsi
    addq %r9, %rsi
    shlq $3, %rsi
    movsd (%rdx,%rsi), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .L_F_k
.L_F_end_k:

    /* Store F[i*nl + j] = sum */
    movq -72(%rbp), %rdx
    movq %r8, %rsi
    imulq %rcx, %rsi
    addq %r9, %rsi
    shlq $3, %rsi
    movsd %xmm0, (%rdx,%rsi)

    incq %r9
    jmp .L_F_j
.L_F_end_j:
    incq %r8
    jmp .L_F_i
.L_F_end_i:

    /************************ G = E*F ************************/
    movq -8(%rbp), %rax    /* ni */
    movq -16(%rbp), %rbx   /* nj (common dimension) */
    movq -32(%rbp), %rcx   /* nl */

    xorl %r8d, %r8d        /* i = 0 (row of E, row of G) */
.L_G_i:
    cmpq %rax, %r8
    jge .L_G_end_i
    xorl %r9d, %r9d        /* j = 0 (column of F, column of G) */
.L_G_j:
    cmpq %rcx, %r9
    jge .L_G_end_j
    xorpd %xmm0, %xmm0
    xorl %r10d, %r10d      /* k = 0 */

.L_G_k:
    cmpq %rbx, %r10
    jge .L_G_end_k
    /* Load E[i*nj + k] */
    movq -48(%rbp), %rdx
    movq %r8, %rsi
    imulq %rbx, %rsi
    addq %r10, %rsi
    shlq $3, %rsi
    movsd (%rdx,%rsi), %xmm1

    /* Load F[k*nl + j] */
    movq -72(%rbp), %rdx
    movq %r10, %rsi
    imulq %rcx, %rsi
    addq %r9, %rsi
    shlq $3, %rsi
    movsd (%rdx,%rsi), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .L_G_k
.L_G_end_k:

    /* Store G[i*nl + j] = sum */
    movq -96(%rbp), %rdx
    movq %r8, %rsi
    imulq %rcx, %rsi
    addq %r9, %rsi
    shlq $3, %rsi
    movsd %xmm0, (%rdx,%rsi)

    incq %r9
    jmp .L_G_j
.L_G_end_j:
    incq %r8
    jmp .L_G_i
.L_G_end_i:

    /* Epilogue */
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
