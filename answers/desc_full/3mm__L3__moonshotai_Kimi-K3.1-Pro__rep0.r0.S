    .text
    .globl mm3
    .type mm3, @function

    /*
     * Matrix multiplication macro.
     *
     * Inputs:
     *   r12 = number of rows
     *   r13 = number of columns
     *   r14 = inner dimension
     *   r8  = left input matrix
     *   rbx = right input matrix
     *   r9  = output matrix
     *
     * For each output row, the first inner product initializes the output,
     * and subsequent inner products accumulate into it.  Four columns are
     * processed at once with AVX, with a scalar tail.
     */
    .macro MATMUL
    movq    %r12, %r11              /* row counter */
    movq    %r13, %r12
    shrq    $2, %r12                /* number of four-column vectors */
    movq    %r13, %r10
    andq    $3, %r10                /* remaining scalar columns */

.Lmm3_row_\@:
    movq    %rbx, %rsi              /* first row of right matrix */
    movq    %r14, %rdx
    decq    %rdx                    /* inner products left after first */

    /* Initialize this output row using inner index zero. */
    vbroadcastsd (%r8), %ymm0
    addq    $8, %r8
    movq    %r9, %rax               /* output pointer */
    movq    %rsi, %rdi              /* right-matrix pointer */
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      .Lmm3_first_tail_test_\@

.Lmm3_first_vector_\@:
    vmulpd  (%rdi), %ymm0, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lmm3_first_vector_\@

.Lmm3_first_tail_test_\@:
    testq   %r10, %r10
    jz      .Lmm3_first_done_\@
    movq    %r10, %rcx

.Lmm3_first_tail_\@:
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lmm3_first_tail_\@

.Lmm3_first_done_\@:
    movq    %rdi, %rsi              /* advance to next right-matrix row */
    testq   %rdx, %rdx
    jz      .Lmm3_row_done_\@

.Lmm3_inner_\@:
    vbroadcastsd (%r8), %ymm0
    addq    $8, %r8
    movq    %r9, %rax
    movq    %rsi, %rdi
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      .Lmm3_accum_tail_test_\@

.Lmm3_accum_vector_\@:
    vmulpd  (%rdi), %ymm0, %ymm1
    vaddpd  (%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lmm3_accum_vector_\@

.Lmm3_accum_tail_test_\@:
    testq   %r10, %r10
    jz      .Lmm3_inner_done_\@
    movq    %r10, %rcx

.Lmm3_accum_tail_\@:
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lmm3_accum_tail_\@

.Lmm3_inner_done_\@:
    movq    %rdi, %rsi
    decq    %rdx
    jnz     .Lmm3_inner_\@

.Lmm3_row_done_\@:
    leaq    (%r9,%r13,8), %r9       /* next output row */
    decq    %r11
    jnz     .Lmm3_row_\@
    .endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp

    /* Save register arguments and pointer arguments needed later. */
    movq    %rdi, -48(%rbp)         /* ni */
    movq    %rsi, -56(%rbp)         /* nj */
    movq    %rdx, -64(%rbp)         /* nk */
    movq    %rcx, -72(%rbp)         /* nl */
    movq    %r8,  -80(%rbp)         /* nm */
    movq    %r9,  -88(%rbp)         /* E */

    movq    32(%rbp), %rax
    movq    %rax, -96(%rbp)         /* F */
    movq    56(%rbp), %rax
    movq    %rax, -104(%rbp)        /* G */

    /* E = A * B: (ni x nk) * (nk x nj). */
    movq    -48(%rbp), %r12
    movq    -56(%rbp), %r13
    movq    -64(%rbp), %r14
    movq    16(%rbp), %r8           /* A */
    movq    24(%rbp), %rbx          /* B */
    movq    -88(%rbp), %r9          /* E */
    MATMUL

    /* F = C * D: (nj x nm) * (nm x nl). */
    movq    -56(%rbp), %r12
    movq    -72(%rbp), %r13
    movq    -80(%rbp), %r14
    movq    40(%rbp), %r8           /* C */
    movq    48(%rbp), %rbx          /* D */
    movq    -96(%rbp), %r9          /* F */
    MATMUL

    /* G = E * F: (ni x nj) * (nj x nl). */
    movq    -48(%rbp), %r12
    movq    -72(%rbp), %r13
    movq    -56(%rbp), %r14
    movq    -88(%rbp), %r8          /* E */
    movq    -96(%rbp), %rbx         /* F */
    movq    -104(%rbp), %r9         /* G */
    MATMUL

    vzeroupper

    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
