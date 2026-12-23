/*
 * void combo_matvec(double *out, const double *Q, double b2, long n,
 *                   double *work, const double *P, double a1, const double *xv);
 *
 * System V AMD64 arguments:
 *   rdi = out      rsi = Q      xmm0 = b2   rdx = n
 *   rcx = work     r8  = P      xmm1 = a1   r9  = xv
 *
 * Computes   out = a1 * (P * xv) + b2 * (Q * xv)
 * using 'work' as scratch space for the intermediate vector P*xv.
 *
 * Matrices are column-major: A(i, j) == A[j*n + i].  Both matrix-products are
 * accumulated column by column,
 *      y += x[j] * column_j(A)     for j = 0 .. n-1,
 * row blocks of 8 being kept in SIMD registers, so every output element
 * receives its terms in exactly the same order as the obvious scalar
 * reference loop (j ascending).
 *
 * Allowed ISA: SSE2 / AVX / AVX2 (256-bit SIMD), no AVX-512, no calls.
 */

        .text
        .globl  combo_matvec
        .type   combo_matvec, @function

combo_matvec:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r12          /* r12 = n                       */
        movq    %r12, %r13
        shlq    $3, %r13            /* r13 = 8*n = column stride (B) */

        movq    %r12, %rbp
        shrq    $3, %rbp            /* rbp = # of full 8-row blocks  */
        xorl    %eax, %eax          /* rax = byte offset of block    */
        testq   %rbp, %rbp
        je      .Ltail_rows

/* ------------------------------------------------------------------ *
 * Main loop: block of 8 rows (i0 .. i0+7) accumulated for all columns.
 *   ymm7/ymm8  -> work rows i0..i0+7   (P * xv)
 *   ymm9/ymm10 -> out  rows i0..i0+7   (Q * xv)
 * ------------------------------------------------------------------ */
.Lblock_loop:
        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10

        leaq    (%r8,%rax),  %r10   /* P column pointer    */
        leaq    (%rsi,%rax), %r11   /* Q column pointer    */
        leaq    (%rcx,%rax), %r14   /* work block pointer  */
        leaq    (%rdi,%rax), %r15   /* out  block pointer  */
        movq    %r9, %rbx           /* xv pointer          */
        movq    %r12, %rdx          /* column counter = n  */

.Lcol_loop:
        vbroadcastsd (%rbx), %ymm2  /* s = xv[j] broadcast to 4 lanes */

        vmovupd (%r10), %ymm3       /* P(i0..i0+3, j) */
        vmovupd 32(%r10), %ymm4     /* P(i0+4..i0+7, j) */
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm8, %ymm8

        vmovupd (%r11), %ymm5       /* Q(i0..i0+3, j) */
        vmovupd 32(%r11), %ymm6     /* Q(i0+4..i0+7, j) */
        vmulpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm9,  %ymm9
        vaddpd  %ymm6, %ymm10, %ymm10

        addq    %r13, %r10
        addq    %r13, %r11
        addq    $8,   %rbx
        decq    %rdx
        jne     .Lcol_loop

        vmovupd %ymm7,  (%r14)      /* work[i0..i0+7] = P*xv block */
        vmovupd %ymm8,  32(%r14)
        vmovupd %ymm9,  (%r15)      /* out [i0..i0+7] = Q*xv block */
        vmovupd %ymm10, 32(%r15)

        addq    $64, %rax
        decq    %rbp
        jne     .Lblock_loop

/* ------------------------------------------------------------------ *
 * Row tail: remaining (n & 7) rows, processed one row at a time with
 * scalar dot products (again in ascending column order).
 * On arrival from the main loop rax already holds the correct offset.
 * ------------------------------------------------------------------ */
.Ltail_rows:
        movq    %r12, %rdx
        andq    $7, %rdx
        je      .Lcombine

.Ltail_row:
        leaq    (%r8,%rax),  %r10   /* row i of P, column 0 */
        leaq    (%rsi,%rax), %r11   /* row i of Q, column 0 */
        movq    %r9, %rbx           /* xv pointer           */
        vxorpd  %xmm2, %xmm2, %xmm2 /* P dot product        */
        vxorpd  %xmm3, %xmm3, %xmm3 /* Q dot product        */
        movq    %r12, %rbp          /* column counter = n   */

.Ltail_j:
        vmovsd  (%r10), %xmm4
        vmovsd  (%rbx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vmovsd  (%r11), %xmm4       /* reuse xv[j] in xmm5  */
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    %r13, %r10
        addq    %r13, %r11
        addq    $8,   %rbx
        decq    %rbp
        jne     .Ltail_j

        vmovsd  %xmm2, (%rcx,%rax)  /* work[i] = (P*xv)[i]  */
        vmovsd  %xmm3, (%rdi,%rax)  /* out [i] = (Q*xv)[i]  */

        addq    $8, %rax
        decq    %rdx
        jne     .Ltail_row

/* ------------------------------------------------------------------ *
 * out[i] = a1 * work[i] + b2 * out[i]
 * ------------------------------------------------------------------ */
.Lcombine:
        vbroadcastsd %xmm1, %ymm15  /* a1 */
        vbroadcastsd %xmm0, %ymm14  /* b2 */
        movq    %rdi, %rax
        movq    %rcx, %rbx
        movq    %r12, %rdx

.Lcombine_loop:
        cmpq    $4, %rdx
        jb      .Lcombine_tail

        vmovupd (%rbx), %ymm2       /* work[i..i+3] */
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%rax), %ymm3       /* out [i..i+3] */
        vmulpd  %ymm14, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rax)

        addq    $32, %rax
        addq    $32, %rbx
        subq    $4, %rdx
        jne     .Lcombine_loop
        jmp     .Ldone

.Lcombine_tail:
        testq   %rdx, %rdx
        je      .Ldone

.Lcombine_tail_loop:
        vmovsd  (%rbx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)

        addq    $8, %rax
        addq    $8, %rbx
        decq    %rdx
        jne     .Lcombine_tail_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   combo_matvec, .-combo_matvec
