/*
 * syrk(long n, long m, double alpha, double beta,
 *      double *C /* n x n, row major */,
 *      const double *A /* n x m, row major */)
 *
 * C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i
 * Entries with j > i are never read or written.
 *
 * Argument registers (System V AMD64):
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *   (FP args do not consume GPR slots, so C is rdx and A is rcx).
 *
 * Numerics: the k-summation is vectorised (two 256-bit accumulators,
 * then a 4-wide chunk, then up to 3 scalar terms) and alpha is applied
 * once to the resulting dot product.  Mathematically equal to the
 * reference loop; the usual (few ulps) round-off tolerance applies.
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* rsp stays 16-byte aligned */

        vmovsd  %xmm0, (%rsp)           /* [rsp]   = alpha */
        vmovsd  %xmm1, 8(%rsp)          /* [rsp+8] = beta  */

        movq    %rdi, %r15              /* r15 = n */
        movq    %rsi, %r14              /* r14 = m */
        movq    %rdx, %r12              /* r12 = C */
        movq    %rcx, %r13              /* r13 = A */

        vbroadcastsd 8(%rsp), %ymm12    /* ymm12 = beta x4 */
        vmovsd  (%rsp), %xmm13          /* xmm13 = alpha  */
        vmovddup %xmm12, %xmm14         /* xmm14 = beta,beta (2-element tail) */

        xorq    %rbx, %rbx              /* i = 0 */
        movq    %r12, %rax              /* rax = Ci = &C[i][0] */
        movq    %r13, %rcx              /* rcx = Ai = &A[i][0] */
        .align  16
.Li:
        /* ---------- phase 1: C[i][0 .. i] *= beta ---------- */
        leaq    8(%rax,%rbx,8), %r10    /* r10 = end = Ci + 8*(i+1) */
        movq    %rax, %r11              /* r11 = p = Ci (walker)   */
.Lp1_vec:
        leaq    32(%r11), %r8
        cmpq    %r10, %r8               /* room for 4 doubles? */
        ja      .Lp1_tail
        vmovupd (%r11), %ymm0
        vmulpd  %ymm12, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        jmp     .Lp1_vec
.Lp1_tail:
        leaq    16(%r11), %r8
        cmpq    %r10, %r8               /* room for 2 doubles? */
        ja      .Lp1_one
        vmovupd (%r11), %xmm0
        vmulpd  %xmm14, %xmm0, %xmm0
        vmovupd %xmm0, (%r11)
        addq    $16, %r11
.Lp1_one:
        cmpq    %r10, %r11              /* room for 1 double? */
        jae     .Lp1_done
        vmovsd  (%r11), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0    /* low lane of xmm14 = beta */
        vmovsd  %xmm0, (%r11)
.Lp1_done:

        /* ---------- phase 2: for j = 0 .. i ---------- */
        movq    %r13, %rdx              /* rdx = Aj = &A[j][0] (starts at row 0) */
        movq    %rax, %rdi              /* rdi = Cij = &C[i][0] */
        leaq    1(%rbx), %rsi           /* j countdown = i+1 (covers j = i) */
        .align  16
.Lj:
        /* dot product of A row i (rcx) and A row j (rdx) over m elements */
        movq    %rcx, %r8
        movq    %rdx, %r9
        movq    %r14, %r11              /* remaining = m */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

.Ldot8:                                 /* 8 elements per iteration, 2x unrolled */
        cmpq    $8, %r11
        jb      .Ldot4
        vmovupd (%r8), %ymm3
        vmovupd (%r9), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r8), %ymm3
        vmovupd 32(%r9), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r8
        addq    $64, %r9
        subq    $8, %r11
        jmp     .Ldot8

.Ldot4:
        vxorpd  %ymm2, %ymm2, %ymm2
        cmpq    $4, %r11
        jb      .Ldot_scalar
        vmovupd (%r8), %ymm3
        vmovupd (%r9), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %r11

.Ldot_scalar:                           /* at most 3 leftover elements */
        vxorpd  %xmm5, %xmm5, %xmm5
        testq   %r11, %r11
        jz      .Ldot_reduce
.Ldot_sloop:
        vmovsd  (%r8), %xmm6
        vmovsd  (%r9), %xmm7
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     .Ldot_sloop

.Ldot_reduce:                           /* ymm0+ymm1+ymm2 -> scalar, then + xmm5 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0     /* (a0+a2, a1+a3) */
        vpermilpd $1, %xmm0, %xmm3      /* swap the two lanes */
        vaddsd  %xmm3, %xmm0, %xmm0     /* total of the 4 lanes */
        vaddsd  %xmm5, %xmm0, %xmm0     /* + scalar leftovers */

        vmulsd  %xmm13, %xmm0, %xmm0    /* alpha * dot */
        vaddsd  (%rdi), %xmm0, %xmm0    /* + beta*C[i][j] (already scaled) */
        vmovsd  %xmm0, (%rdi)           /* j <= i: lower triangle only */

        addq    $8, %rdi                /* next column */
        leaq    (%rdx,%r14,8), %rdx     /* next A row: Aj += 8*m */
        decq    %rsi
        jnz     .Lj

        /* next row */
        leaq    (%rax,%r15,8), %rax     /* Ci += 8*n */
        leaq    (%rcx,%r14,8), %rcx     /* Ai += 8*m */
        incq    %rbx
        cmpq    %r15, %rbx
        jb      .Li

        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
