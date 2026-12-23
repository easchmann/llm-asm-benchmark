/* spmv:  y = M*x  for a CSR sparse matrix.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 argument registers:
 *   rdi = nrows      rsi = ncols     rdx = rowptr
 *   rcx = col        r8  = val       r9  = x
 *   y is the 7th argument, passed on the stack at 8(%rsp) on entry.
 *
 * Register use inside:
 *   r10 = y          r11 = i (row)   rax = j (nonzero index)
 *   rsi = rowptr[i+1] (row end; ncols is not needed)
 *   rbx = scratch (column index)
 *   ymm0/ymm3 = partial-sum accumulators, xmm1/xmm2 = temporaries
 *
 * The inner loop gathers x[col[j]] with scalar loads into a vector,
 * multiplies by a vector of val[j], and accumulates (8 nonzeros per
 * iteration, two accumulators), with 4-wide and scalar epilogues.
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10              /* r10 = y (above saved rbx) */
    xorl    %r11d, %r11d                /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone                      /* nrows <= 0: nothing to do */

.Lrow_loop:
    movq    (%rdx,%r11,8), %rax         /* j   = rowptr[i]   */
    movq    8(%rdx,%r11,8), %rsi        /* end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0         /* accumulator 0 = 0 */
    vxorpd  %xmm3, %xmm3, %xmm3         /* accumulator 1 = 0 */

    cmpq    %rsi, %rax
    jge     .Lstore_row                 /* empty row: store 0.0 */

    /* ---------------- 8 nonzeros per iteration ---------------- */
.Lloop8_test:
    leaq    8(%rax), %rbx
    cmpq    %rsi, %rbx
    jg      .Lloop4_test                /* fewer than 8 left */

    /* x[col[j+0..3]] -> ymm1 */
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm1
    movq    8(%rcx,%rax,8), %rbx
    vmovhpd (%r9,%rbx,8), %xmm1, %xmm1
    movq    16(%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm2
    movq    24(%rcx,%rax,8), %rbx
    vmovhpd (%r9,%rbx,8), %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vmulpd  (%r8,%rax,8), %ymm1, %ymm1  /* val[j+0..3] * x[col[...]] */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* x[col[j+4..7]] -> ymm1 */
    movq    32(%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm1
    movq    40(%rcx,%rax,8), %rbx
    vmovhpd (%r9,%rbx,8), %xmm1, %xmm1
    movq    48(%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm2
    movq    56(%rcx,%rax,8), %rbx
    vmovhpd (%r9,%rbx,8), %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vmulpd  32(%r8,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    addq    $8, %rax
    jmp     .Lloop8_test

    /* ---------------- up to one 4-nonzero block ---------------- */
.Lloop4_test:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    jg      .Ltail_test                 /* fewer than 4 left */

    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm1
    movq    8(%rcx,%rax,8), %rbx
    vmovhpd (%r9,%rbx,8), %xmm1, %xmm1
    movq    16(%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm2
    movq    24(%rcx,%rax,8), %rbx
    vmovhpd (%r9,%rbx,8), %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vmulpd  (%r8,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax

    /* ---------------- scalar tail (< 4 nonzeros) ---------------- */
.Ltail_test:
    cmpq    %rsi, %rax
    jge     .Lstore_row
.Ltail_loop:
    movq    (%rcx,%rax,8), %rbx         /* rbx = col[j] */
    vmovsd  (%r9,%rbx,8), %xmm1         /* xmm1 = x[col[j]] */
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1  /* * val[j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Ltail_loop

    /* -------- horizontal reduction, store y[i], next row -------- */
.Lstore_row:
    vaddpd      %ymm3, %ymm0, %ymm0     /* merge the two accumulators */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0     /* xmm0 = full row dot product */
    vmovsd      %xmm0, (%r10,%r11,8)    /* y[i] = result */

    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
