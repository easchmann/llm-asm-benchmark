/*
 * spmv - sparse matrix (CSR) times dense vector: y = M * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y)
 *
 * System V AMD64 calling convention, GNU assembler (AT&T syntax).
 * Uses SSE2/AVX (no AVX-512, no calls).
 *
 * Register map:
 *   rdi : remaining row count
 *   rdx : current rowptr pointer (advances 8 bytes per row)
 *   rcx : col base pointer
 *   r8  : val base pointer
 *   r9  : x base pointer
 *   r10 : current y output pointer
 *   rsi : current col pointer (within row)
 *   r11 : end col pointer (one past last nonzero of row)
 *   rax : current val pointer (within row)
 *   rbx : scratch (byte count / main-loop limit)   [callee-saved]
 *   r12 : scratch (column index holder)            [callee-saved]
 *   xmm0..xmm3 : four independent dot-product accumulators
 *   xmm4..xmm7 : temporaries
 */

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    /* At entry [rsp]=retaddr; after two pushes retaddr is at 16(%rsp),
       so y (7th argument) is at 16+8 = 24(%rsp). */
    movq    24(%rsp), %r10          /* r10 = y */

/*
 * ---- row loop (one iteration per matrix row) ----
 */
.Lrow_loop:
    movq    (%rdx), %rax            /* rax = start = rowptr[i]   */
    movq    8(%rdx), %r11           /* r11 = end   = rowptr[i+1] */
    addq    $8, %rdx                /* advance rowptr pointer    */

    /* byte pointers into col / val for this row */
    leaq    (%rcx,%rax,8), %rsi     /* rsi = col  + start        */
    leaq    (%r8, %rax,8), %rax     /* rax = val  + start        */
    leaq    (%rcx,%r11,8), %r11     /* r11 = col  + end          */

    vxorpd  %xmm0, %xmm0, %xmm0     /* clear the four accumulators */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    /*
     * count = end - start, in bytes.  The main (blocked) loop handles
     * 4 nonzeros per iteration; the scalar tail loop takes the rest.
     */
    movq    %r11, %rbx
    subq    %rsi, %rbx              /* rbx = remaining bytes      */
    cmpq    $32, %rbx
    jb      .Ltail                  /* fewer than 4 nonzeros      */

    leaq    -32(%r11), %rbx         /* rbx = main loop limit      */

/*
 * ---- main loop: 4 nonzeros per iteration, 4 accumulators ----
 */
.Lmain:
    movq    0(%rsi), %r12           /* col index of nonzero 0     */
    vmovsd  (%r9,%r12,8), %xmm4     /* x[col]                     */
    vmulsd  0(%rax), %xmm4, %xmm4   /* x[col] * val               */
    vaddsd  %xmm4, %xmm0, %xmm0

    movq    8(%rsi), %r12
    vmovsd  (%r9,%r12,8), %xmm5
    vmulsd  8(%rax), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    movq    16(%rsi), %r12
    vmovsd  (%r9,%r12,8), %xmm6
    vmulsd  16(%rax), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    movq    24(%rsi), %r12
    vmovsd  (%r9,%r12,8), %xmm7
    vmulsd  24(%rax), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    addq    $32, %rsi               /* advance col pointer (4*8)  */
    addq    $32, %rax               /* advance val pointer        */
    cmpq    %rbx, %rsi              /* reached the limit?         */
    jbe     .Lmain

/*
 * ---- tail loop: 0..3 remaining nonzeros ----
 */
.Ltail:
    cmpq    %r11, %rsi
    jae     .Lstore                 /* row exhausted (or empty)   */
.Ltail_loop:
    movq    (%rsi), %r12
    vmovsd  (%r9,%r12,8), %xmm4
    vmulsd  (%rax), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rax
    cmpq    %r11, %rsi
    jb      .Ltail_loop

/*
 * ---- combine accumulators, store result, next row ----
 */
.Lstore:
    vaddsd  %xmm1, %xmm0, %xmm0     /* horizontal sum of the four */
    vaddsd  %xmm3, %xmm2, %xmm2     /* partial dot products       */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)           /* y[i] = row dot product     */
    addq    $8, %r10

    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size   spmv, .-spmv
