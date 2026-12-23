/*
 *  void atax(long m, long n, const double *A, const double *x,
 *            double *y, double *tmp);
 *
 *  Dataflow (PolyBench "atax"):
 *
 *      tmp[i] = sum_j A[i*n + j] * x[j]        (i = 0 .. m-1)
 *      y[j]   = sum_i A[i*n + j] * tmp[i]      (j = 0 .. n-1)
 *
 *  Implementation notes
 *  --------------------
 *  * Kernel 1 computes the row dot products one element at a time, always in
 *    increasing j order, so the result is bit-for-bit identical to what a
 *    straightforward C implementation produces (no reassociation, no FMA).
 *  * Kernel 2 (y = A^T * tmp) is vectorised: a SIMD register holds several
 *    *columns*, i.e. each lane owns its own single accumulation chain over i.
 *    Processing i in increasing order therefore changes nothing numerically -
 *    the vector version is exactly equivalent to scalar code - but it lets
 *    the machine issue 4 (AVX) products per cycle.
 *  * Register use (System V AMD64):
 *      rbx = m, r12 = n, r13 = A, r14 = tmp, r15 = x, r10 = row stride (8*n),
 *      r11 = scratch, the y pointer is kept in the stack slot created below.
 *
 *  Uses SSE2/AVX 256-bit vector instructions only; no AVX-512, no calls.
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8                  /* y: stashed, r11 is used as scratch in kernel 1 */

    movq    %rdi, %rbx           /* m  */
    movq    %rsi, %r12           /* n  */
    movq    %rdx, %r13           /* A  */
    movq    %rcx, %r15           /* x  */
    movq    %r9,  %r14           /* tmp */

    movq    %r12, %r10           /* row stride in bytes = 8*n */
    shlq    $3,   %r10

    /*--------------------------------------------------------------------
     * Kernel 1:  tmp[i] = A[i,:] . x       (strictly increasing j order)
     *
     * Four rows are processed together (four independent scalar accumulators)
     * so that the latency of the serial accumulation is hidden behind the
     * other rows instead of stalling the pipeline.
     *-------------------------------------------------------------------*/
    movq    %r13, %rax           /* row 0 of the current group   */
    leaq    (%rax,%r10), %rdx    /* row 1                        */
    leaq    (%rdx,%r10), %rsi    /* row 2                        */
    leaq    (%rsi,%r10), %rdi    /* row 3                        */
    movq    %rbx, %r11           /* rows left                    */
    movq    %r14, %r9            /* write pointer into tmp       */

.L1_4rows:
    cmpq    $4, %r11
    jl      .L1_rows

    vxorpd  %xmm0, %xmm0, %xmm0     /* acc for row 0 */
    vxorpd  %xmm1, %xmm1, %xmm1     /* acc for row 1 */
    vxorpd  %xmm2, %xmm2, %xmm2     /* acc for row 2 */
    vxorpd  %xmm3, %xmm3, %xmm3     /* acc for row 3 */
    xorq    %r8, %r8                /* j = 0 */

.L1_j:
    vmovsd  (%rax,%r8,8), %xmm5
    vmulsd  (%r15,%r8,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vmovsd  (%rdx,%r8,8), %xmm6
    vmulsd  (%r15,%r8,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1

    vmovsd  (%rsi,%r8,8), %xmm7
    vmulsd  (%r15,%r8,8), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    vmovsd  (%rdi,%r8,8), %xmm8
    vmulsd  (%r15,%r8,8), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3

    incq    %r8
    cmpq    %r12, %r8
    jne     .L1_j

    vmovsd  %xmm0, (%r9)           /* tmp[i+0] */
    vmovsd  %xmm1, 8(%r9)          /* tmp[i+1] */
    vmovsd  %xmm2, 16(%r9)         /* tmp[i+2] */
    vmovsd  %xmm3, 24(%r9)         /* tmp[i+3] */
    addq    $32, %r9

    addq    %r10, %rax             /* next group of four rows */
    addq    %r10, %rdx
    addq    %r10, %rsi
    addq    %r10, %rdi
    subq    $4, %r11
    jmp     .L1_4rows

    /* single rows: used for m < 4 and for the remaining 1..3 rows */
.L1_rows:
    testq   %r11, %r11
    jz      .L1_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r8, %r8
.L1_j1:
    vmovsd  (%rax,%r8,8), %xmm5
    vmulsd  (%r15,%r8,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %r8
    cmpq    %r12, %r8
    jne     .L1_j1

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    %r10, %rax             /* next row */
    decq    %r11
    jmp     .L1_rows

.L1_done:

    /*--------------------------------------------------------------------
     * Kernel 2:  y = A^T * tmp
     *
     * Outer loop over column chunks, inner loop over rows i = 0 .. m-1.
     * A vector register holds 4 columns, so each lane computes exactly the
     * scalar accumulation  acc = 0.0 + t0*a0 + t1*a1 + ...  in increasing i,
     * keeping the numerical result identical to the scalar implementation.
     *-------------------------------------------------------------------*/
    movq    (%rsp), %r11           /* y                          */
    movq    %r13, %rax             /* A: first column of chunk   */
    movq    %r11, %rdx             /* y + 8*j0                   */
    movq    %r12, %rcx             /* columns left               */

.L2_16:                            /* 16 columns (4 ymm accumulators) */
    cmpq    $16, %rcx
    jl      .L2_4

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r14, %r8              /* tmp */
    movq    %rax, %rsi             /* A row i of this chunk */
    movq    %rbx, %rdi             /* rows left */

.L2_16r:
    vbroadcastsd (%r8), %ymm4         /* tmp[i] */
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    %r10, %rsi             /* next row */
    addq    $8, %r8
    decq    %rdi
    jnz     .L2_16r

    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, 32(%rdx)
    vmovupd %ymm2, 64(%rdx)
    vmovupd %ymm3, 96(%rdx)

    addq    $128, %rdx
    addq    $128, %rax
    subq    $16, %rcx
    jmp     .L2_16

.L2_4:                             /* 4 columns (1 ymm accumulator) */
    cmpq    $4, %rcx
    jl      .L2_col

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %r8
    movq    %rax, %rsi
    movq    %rbx, %rdi

.L2_4r:
    vbroadcastsd (%r8), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r10, %rsi
    addq    $8, %r8
    decq    %rdi
    jnz     .L2_4r

    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .L2_4

.L2_col:                           /* n % 4 remaining columns, one at a time */
    testq   %rcx, %rcx
    jz      .L2_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r14, %r8
    movq    %rax, %rsi
    movq    %rbx, %rdi

.L2_col_i:
    vmovsd  (%rsi), %xmm5
    vmulsd  (%r8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    %r10, %rsi
    addq    $8, %r8
    decq    %rdi
    jnz     .L2_col_i

    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rcx
    jmp     .L2_col

.L2_done:
    vzeroupper

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
