/*
 * void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner)
 *
 * System V AMD64 ABI argument registers:
 *   P = rdi, U = rsi, s = xmm0, V = rdx, rows = rcx, t = xmm1,
 *   cols = r8, inner = r9
 *
 * Computes P = t*P + s*(U times V), all matrices stored column-major.
 *
 * Register allocation:
 *   rbx = 8*rows    (byte stride of one column of U and of P)
 *   r12 = inner rounded down to a multiple of 4
 *   rax = row index i
 *   r10 = walking pointer into U
 *   r11 = inner-product index k
 *   ymm6/xmm6 = s broadcast to all lanes
 *   ymm5/xmm5 = t broadcast to all lanes
 *
 * For each column j, each group of 4 rows i is accumulated in registers:
 *   acc = sum_k U(i,k)*V(k,j);  P(i,j) = t*P(i,j) + s*acc
 * The k loop is unrolled by 4 with independent accumulators to hide
 * the floating-point add latency. Remaining rows are handled scalar.
 */

    .text
    .globl  blend_product
    .type   blend_product, @function
blend_product:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm6          /* s in all lanes */
    vbroadcastsd %xmm1, %ymm5          /* t in all lanes */

    movq    %rcx, %rbx
    shlq    $3, %rbx                   /* rbx = 8*rows */
    movq    %r9, %r12
    andq    $-4, %r12                  /* r12 = inner & ~3 */

    testq   %r8, %r8
    jz      .Ldone

.Lcol_loop:
    xorl    %eax, %eax                 /* i = 0 */
    jmp     .Lcheck_vec

    /* ---- vector path: 4 rows at a time ---- */
.Lrow_vec:
    leaq    (%rsi,%rax,8), %r10        /* r10 = &U[i] (column k = 0) */
    vxorpd  %ymm2, %ymm2, %ymm2        /* acc0 */
    vxorpd  %ymm7, %ymm7, %ymm7        /* acc1 */
    vxorpd  %ymm8, %ymm8, %ymm8        /* acc2 */
    vxorpd  %ymm9, %ymm9, %ymm9        /* acc3 */
    xorl    %r11d, %r11d               /* k = 0 */
    testq   %r12, %r12
    jz      .Lk_rem_check

.Lk_main:
    vbroadcastsd (%rdx,%r11,8), %ymm1  /* V(k, j) */
    vmulpd  (%r10), %ymm1, %ymm3       /* U(i..i+3, k) * V(k, j) */
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    %rbx, %r10
    vbroadcastsd 8(%rdx,%r11,8), %ymm1
    vmulpd  (%r10), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7
    addq    %rbx, %r10
    vbroadcastsd 16(%rdx,%r11,8), %ymm1
    vmulpd  (%r10), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm8, %ymm8
    addq    %rbx, %r10
    vbroadcastsd 24(%rdx,%r11,8), %ymm1
    vmulpd  (%r10), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm9, %ymm9
    addq    %rbx, %r10
    addq    $4, %r11
    cmpq    %r12, %r11
    jb      .Lk_main

.Lk_rem_check:
    cmpq    %r9, %r11                  /* any leftover k values? */
    jae     .Lk_sum
.Lk_rem:
    vbroadcastsd (%rdx,%r11,8), %ymm1
    vmulpd  (%r10), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    %rbx, %r10
    incq    %r11
    cmpq    %r9, %r11
    jb      .Lk_rem

.Lk_sum:
    vaddpd  %ymm7, %ymm2, %ymm2        /* combine the 4 partial sums */
    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2        /* acc = sum_k U(i,k)*V(k,j) */
    vmulpd  %ymm2, %ymm6, %ymm3        /* s*acc */
    vmulpd  (%rdi,%rax,8), %ymm5, %ymm4 /* t*P(i,j) */
    vaddpd  %ymm3, %ymm4, %ymm4        /* t*P + s*acc */
    vmovupd %ymm4, (%rdi,%rax,8)
    addq    $4, %rax

.Lcheck_vec:
    movq    %rcx, %r10
    subq    %rax, %r10                 /* rows remaining in this column */
    cmpq    $4, %r10
    jge     .Lrow_vec

    /* ---- scalar tail for the remaining (up to 3) rows ---- */
    cmpq    %rcx, %rax
    jge     .Lnext_col
.Lrow_scalar:
    leaq    (%rsi,%rax,8), %r10
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %r11d, %r11d
.Lk_scalar:
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  (%r10), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %rbx, %r10
    incq    %r11
    cmpq    %r9, %r11
    jb      .Lk_scalar
    vmulsd  %xmm2, %xmm6, %xmm3        /* s*acc */
    vmulsd  (%rdi,%rax,8), %xmm5, %xmm4 /* t*P */
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lrow_scalar

.Lnext_col:
    addq    %rbx, %rdi                 /* P += one column (rows elements) */
    leaq    (%rdx,%r9,8), %rdx         /* V += one column (inner elements) */
    decq    %r8
    jnz     .Lcol_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   blend_product, .-blend_product

    .section .note.GNU-stack,"",@progbits
