/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Reference semantics:
 *   for (i = 0; i < m; i++) s[i] = 0.0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0.0;
 *       for (j = 0; j < m; j++) {
 *           s[j] = s[j] + r[i] * A[i*m + j];
 *           q[i] = q[i] + A[i*m + j] * p[j];
 *       }
 *   }
 *
 * A is n x m row-major: A[i*m + j] = *(A + i*m + j).
 *
 * Register/arg map (System V AMD64):
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *   rax, r10, r11 : scratch;  ymm0 = r[i] broadcast;  ymm3 = q[i] accumulator
 *
 * The s[] update is done lane-wise with vmulpd/vaddpd (no FMA contraction),
 * preserving exactly the scalar rounding sequence, so s matches the C code
 * bit-for-bit.  q[i] is accumulated in 4 lanes and horizontally reduced at
 * the end of each row.
 *
 * Uses only AVX plus the single AVX2 instruction vbroadcastsd (no AVX-512,
 * no calls, no callee-saved registers clobbered).
 */

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    movq    8(%rsp), %r10           /* %r10 -> r[] (7th argument, on stack) */

    /* ---------------- zero s[0 .. m-1] ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = +0.0 */
    movq    %rdi, %r11
    andq    $-4, %r11               /* m4 = m & ~3 */
    xorl    %eax, %eax
    cmpq    %r11, %rax
    jae     .Lz_tail
.Lz_vec:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lz_vec
.Lz_tail:
    cmpq    %rdi, %rax
    jae     .Lz_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz_tail
.Lz_done:

    testq   %rsi, %rsi
    je      .Ldone

    /* ---------------- main loop: one row of A per iteration ---------------- */
    .p2align 5
.Lrow:
    vbroadcastsd (%r10), %ymm0      /* all lanes = r[i] */
    vxorpd  %ymm3, %ymm3, %ymm3     /* q accumulator, 4 lanes = 0 */
    movq    %rdi, %r11
    andq    $-4, %r11               /* m4 */
    xorl    %eax, %eax              /* j = 0 */
    cmpq    %r11, %rax
    jae     .Ltail

    .p2align 5
.Linner:
    vmovupd (%rdx,%rax,8), %ymm1    /* A[i*m+j .. j+3] */
    vmulpd  %ymm0, %ymm1, %ymm4     /* r[i] * A */
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)    /* s[j..j+3] += r[i]*A */
    vmulpd  (%r9,%rax,8), %ymm1, %ymm5  /* A * p */
    vaddpd  %ymm5, %ymm3, %ymm3     /* qacc += A*p */
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Linner

    .p2align 4
.Ltail:
    cmpq    %rdi, %rax
    jae     .Lqstore
    vmovsd  (%rdx,%rax,8), %xmm1    /* a = A[i*m+j] */
    vmulsd  %xmm0, %xmm1, %xmm4     /* r[i]*a */
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)    /* s[j] += r[i]*a */
    vmulsd  (%r9,%rax,8), %xmm1, %xmm2  /* a*p[j] */
    vaddsd  %xmm2, %xmm3, %xmm3     /* qacc += a*p[j] */
    incq    %rax
    jmp     .Ltail

.Lqstore:
    /* horizontal reduction of %ymm3 -> q[i] */
    vextractf128 $1, %ymm3, %xmm4   /* {S2, S3} */
    vaddpd  %xmm4, %xmm3, %xmm4     /* {S0+S2, S1+S3} */
    vhaddpd %xmm4, %xmm4, %xmm4     /* lane0 = grand total */
    vmovsd  %xmm4, (%r8)            /* q[i] */

    addq    $8, %r8                 /* next q slot */
    addq    $8, %r10                /* next r element */
    leaq    (%rdx,%rdi,8), %rdx     /* advance A to next row */
    decq    %rsi
    jnz     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
