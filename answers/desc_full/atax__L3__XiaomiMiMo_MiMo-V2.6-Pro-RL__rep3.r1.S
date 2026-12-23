/*
 *  void atax(long m, long n, const double *A, const double *x,
 *            double *y, double *tmp);
 *
 *  PolyBench "atax":
 *
 *      tmp[i] = sum_j A[i*n + j] * x[j]      (i = 0 .. m-1)
 *      y[j]   = sum_i A[i*n + j] * tmp[i]    (j = 0 .. n-1)
 *
 *  System V AMD64 register use:
 *      rbx = m, r12 = n, r13 = A, r15 = x, r14 = tmp
 *      r10 = row stride in bytes = 8*n
 *      y is stashed on the stack at 0(%rsp) for the whole call
 *      rax, rcx, rdx, rsi, rdi, r8, r9, r11 are scratch
 *
 *  Numerics: kernel 1 runs j = 0,1,2,... in one scalar accumulator per row,
 *  exactly like the C reference.  Kernel 2 puts 4/8 *columns* in one SIMD
 *  register (one lane per column, one accumulation chain over rows i =
 *  0,1,2,...), which is bit-identical to the scalar reference as well.
 *
 *  SSE2/AVX only (no AVX-512), no function calls.
 *
 *  NOTE (bug fixed here): a group of 4 rows must advance the row base by
 *  4*rowstride, not by one rowstride.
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
    pushq   %r8                 /* y */

    movq    %rdi, %rbx          /* m   */
    movq    %rsi, %r12          /* n   */
    movq    %rdx, %r13          /* A   */
    movq    %rcx, %r15          /* x   */
    movq    %r9,  %r14          /* tmp */

    movq    %r12, %r10
    shlq    $3,   %r10          /* r10 = 8*n  (bytes per row) */

    /*--------------------------------------------------------------------
     *  Kernel 1:  tmp[i] = A[i,:] * x
     *
     *  rax = current row of A, r9 = current slot of tmp, r11 = rows left.
     *-------------------------------------------------------------------*/
    movq    %r13, %rax
    movq    %r14, %r9
    movq    %rbx, %r11

.L1_group:
    cmpq    $4, %r11
    jl      .L1_tail

    leaq    (%rax,%r10), %rdx       /* row i+1 */
    leaq    (%rdx,%r10), %rsi       /* row i+2 */
    leaq    (%rsi,%r10), %rdi       /* row i+3 */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xorq    %r8, %r8                /* j = 0 */
.L1_group_j:
    vmovsd  (%r15,%r8,8), %xmm8     /* x[j] (shared by the four rows) */

    vmovsd  (%rax,%r8,8), %xmm4
    vmulsd  %xmm8, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  (%rdx,%r8,8), %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    vmovsd  (%rsi,%r8,8), %xmm6
    vmulsd  %xmm8, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vmovsd  (%rdi,%r8,8), %xmm7
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    incq    %r8
    cmpq    %r12, %r8
    jl      .L1_group_j

    vmovsd  %xmm0, (%r9)            /* tmp[i+0] */
    vmovsd  %xmm1, 8(%r9)           /* tmp[i+1] */
    vmovsd  %xmm2, 16(%r9)          /* tmp[i+2] */
    vmovsd  %xmm3, 24(%r9)          /* tmp[i+3] */
    addq    $32, %r9

    leaq    (%rax,%r10,4), %rax     /* advance by FOUR rows */
    subq    $4, %r11
    jmp     .L1_group

.L1_tail:                           /* remaining 0..3 rows (m < 4 as well) */
    testq   %r11, %r11
    jz      .L1_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r8, %r8
.L1_tail_j:
    vmovsd  (%rax,%r8,8), %xmm4
    vmulsd  (%r15,%r8,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r8
    cmpq    %r12, %r8
    jl      .L1_tail_j

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    %r10, %rax
    decq    %r11
    jmp     .L1_tail

.L1_done:

    /*--------------------------------------------------------------------
     *  Kernel 2:  y[j] = sum_i A[i*n + j] * tmp[i]
     *
     *  rax = first column of the current chunk of A,
     *  rdx = first output slot of the chunk,
     *  rcx = columns left.
     *-------------------------------------------------------------------*/
    movq    (%rsp), %rdx            /* y */
    movq    %r13, %rax
    movq    %r12, %rcx

.L2_8:                              /* 8 columns at a time */
    cmpq    $8, %rcx
    jl      .L2_4

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %r14, %r8               /* tmp */
    movq    %rax, %rsi              /* A row i */
    movq    %rbx, %rdi              /* rows left */
.L2_8_rows:
    vbroadcastsd (%r8), %ymm4       /* tmp[i] */
    vmovupd (%rsi), %ymm5           /* columns j0..j0+3 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm5         /* columns j0+4..j0+7 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    %r10, %rsi
    addq    $8, %r8
    decq    %rdi
    jnz     .L2_8_rows

    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, 32(%rdx)
    addq    $64, %rdx
    addq    $64, %rax
    subq    $8, %rcx
    jmp     .L2_8

.L2_4:                              /* 4 columns at a time */
    cmpq    $4, %rcx
    jl      .L2_col

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %r8
    movq    %rax, %rsi
    movq    %rbx, %rdi
.L2_4_rows:
    vbroadcastsd (%r8), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r10, %rsi
    addq    $8, %r8
    decq    %rdi
    jnz     .L2_4_rows

    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .L2_4

.L2_col:                            /* n % 4 columns, one at a time */
    testq   %rcx, %rcx
    jz      .L2_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r14, %r8
    movq    %rax, %rsi
    movq    %rbx, %rdi
.L2_col_rows:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%r8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r10, %rsi
    addq    $8, %r8
    decq    %rdi
    jnz     .L2_col_rows

    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rcx
    jmp     .L2_col

.L2_done:
    vzeroupper

    addq    $8, %rsp            /* drop saved y */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
