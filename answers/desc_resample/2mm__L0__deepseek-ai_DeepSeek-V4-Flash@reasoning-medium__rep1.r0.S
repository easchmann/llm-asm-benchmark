/* mm2 implementation in AT&T syntax for x86-64 Linux */

    .text
    .globl mm2
    .type mm2, @function

mm2:
    /* Save callee-saved registers and set up frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    /* Save integer arguments */
    movq    %rdi, -8(%rbp)      /* ni */
    movq    %rsi, -16(%rbp)     /* nj */
    movq    %rdx, -24(%rbp)     /* nk */
    movq    %rcx, -32(%rbp)     /* nl */

    /* Save floating-point arguments */
    movsd   %xmm0, -40(%rbp)    /* alpha */
    movsd   %xmm1, -48(%rbp)    /* beta */

    /* Load pointer arguments from stack */
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)     /* tmp */
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)     /* A */
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)     /* B */
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)     /* C */
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)     /* D */

    /* Load sizes into callee-saved registers */
    movq    -8(%rbp), %r12      /* ni */
    movq    -16(%rbp), %r13     /* nj */
    movq    -24(%rbp), %r14     /* nk */
    movq    -32(%rbp), %r15     /* nl */

    /* ================= Phase 1: tmp = alpha * A * B ================= */
    xorl    %r8d, %r8d          /* i = 0 */
.L1_i_loop:
    cmpq    %r12, %r8           /* i >= ni ? */
    jge     .L1_end_i

    /* tptr = tmp + i * nj */
    movq    -56(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r13, %rcx          /* i * nj */
    leaq    (%rax,%rcx,8), %rbx /* tptr */

    /* aptr = A + i * nk */
    movq    -64(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r14, %rcx          /* i * nk */
    leaq    (%rax,%rcx,8), %rsi /* aptr */

    xorl    %r9d, %r9d          /* j = 0 */
.L1_j_loop:
    cmpq    %r13, %r9           /* j >= nj ? */
    jge     .L1_next_i

    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0

    /* load alpha */
    movsd   -40(%rbp), %xmm1

    /* bptr = B + j */
    movq    -72(%rbp), %rax
    leaq    (%rax,%r9,8), %rdi  /* bptr */

    xorl    %r10d, %r10d        /* k = 0 */
.L1_k_loop:
    cmpq    %r14, %r10          /* k >= nk ? */
    jge     .L1_store_tmp

    /* load aptr[k] */
    movsd   (%rsi,%r10,8), %xmm2

    /* load B[k*nj + j] (offset = k*nj) */
    movq    %r10, %rcx
    imulq   %r13, %rcx
    movsd   (%rdi,%rcx,8), %xmm3

    /* sum += alpha * a * b */
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0

    incq    %r10
    jmp     .L1_k_loop

.L1_store_tmp:
    movsd   %xmm0, (%rbx)       /* *tptr = sum */
    addq    $8, %rbx
    incq    %r9
    jmp     .L1_j_loop

.L1_next_i:
    incq    %r8
    jmp     .L1_i_loop
.L1_end_i:

    /* ================= Phase 2: D = beta * D + tmp * C ================= */
    xorl    %r8d, %r8d          /* i = 0 */
.L2_i_loop:
    cmpq    %r12, %r8           /* i >= ni ? */
    jge     .L2_end_i

    /* dptr = D + i * nl */
    movq    -88(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r15, %rcx          /* i * nl */
    leaq    (%rax,%rcx,8), %rdi /* dptr */

    /* tptr = tmp + i * nj */
    movq    -56(%rbp), %rax
    movq    %r8, %rcx
    imulq   %r13, %rcx          /* i * nj */
    leaq    (%rax,%rcx,8), %rsi /* tptr */

    xorl    %r9d, %r9d          /* j = 0 */
.L2_j_loop:
    cmpq    %r15, %r9           /* j >= nl ? */
    jge     .L2_next_i

    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0

    /* cptr = C + j */
    movq    -80(%rbp), %rax
    leaq    (%rax,%r9,8), %rbx  /* cptr */

    xorl    %r10d, %r10d        /* k = 0 */
.L2_k_loop:
    cmpq    %r13, %r10          /* k >= nj ? */
    jge     .L2_finish_j

    /* load tmp[k] (tptr + k) */
    movsd   (%rsi,%r10,8), %xmm1

    /* load C[k*nl + j] (offset = k*nl) */
    movq    %r10, %rcx
    imulq   %r15, %rcx
    movsd   (%rbx,%rcx,8), %xmm2

    /* sum += tmp[k] * C[k*nl + j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L2_k_loop

.L2_finish_j:
    /* *dptr = beta * (*dptr) + sum */
    movsd   -48(%rbp), %xmm2    /* beta */
    movsd   (%rdi), %xmm1       /* dval */
    mulsd   %xmm2, %xmm1        /* beta * dval */
    addsd   %xmm0, %xmm1        /* + sum */
    movsd   %xmm1, (%rdi)

    addq    $8, %rdi
    incq    %r9
    jmp     .L2_j_loop

.L2_next_i:
    incq    %r8
    jmp     .L2_i_loop
.L2_end_i:

    /* Epilogue */
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
