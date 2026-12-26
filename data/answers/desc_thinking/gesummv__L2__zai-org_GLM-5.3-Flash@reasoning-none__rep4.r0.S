/*
 * gesummv.S -- y = alpha * A * x + beta * B * x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 (GNU/Linux) argument placement:
 *   rdi = n        xmm0 = alpha
 *   rsi = A        xmm1 = beta
 *   rdx = B
 *   rcx = tmp
 *   r8  = x
 *   r9  = y
 *
 * A and B are n x n, row-major, so row i starts at base + i*8n bytes.
 * For each row i the two dot products
 *       sA = sum_j A[i][j]*x[j],   sB = sum_j B[i][j]*x[j]
 * are accumulated with AVX (four 128-bit lanes per YMM accumulator),
 * leftover columns (n mod 4) are handled by a scalar tail loop, the
 * lanes are folded with vextractf128/vaddpd/vhaddpd, and finally
 *       y[i] = alpha*sA + beta*sB.
 * tmp is not needed by this implementation and is left untouched.
 * Only AVX is used (no AVX-512, no FMA); no function calls; only
 * call-clobbered registers are modified.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        movq    %rdi, %r11              /* r11 = n * 8 = row stride (bytes) */
        shlq    $3, %r11
        movq    %r11, %r10
        andq    $-32, %r10              /* r10 = bytes handled by AVX loop
                                           (= 32 * floor(n / 4)) */
        movapd  %xmm0, %xmm8            /* xmm8 = alpha */
        movapd  %xmm1, %xmm9            /* xmm9 = beta */
        testq   %rdi, %rdi
        jle     .Ldone                  /* nothing to do if n <= 0 (spec: n >= 1) */

.Lrow:                                  /* ---- produce one y[i] ---------- */
        vxorpd  %ymm4, %ymm4, %ymm4     /* accA: 4 partial sums of A[i,:]*x */
        vxorpd  %ymm5, %ymm5, %ymm5     /* accB: 4 partial sums of B[i,:]*x */
        xorl    %eax, %eax              /* byte offset of column j */

.Lvec4:                                 /* ---- 4 columns per iteration --- */
        vmovupd (%rsi,%rax), %ymm2      /* A[i, j..j+3] */
        vmovupd (%r8,%rax),  %ymm3      /* x[j..j+3] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd (%rdx,%rax), %ymm2      /* B[i, j..j+3] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $32, %rax
        cmpq    %r10, %rax
        jb      .Lvec4

        cmpq    %r11, %rax
        jae     .Lreduce
.Ltail:                                 /* ---- leftover columns ---------- */
        vmovsd  (%rsi,%rax), %xmm2      /* A[i,j] */
        vmulsd  (%r8,%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4     /* fold into accA lane 0 */
        vmovsd  (%rdx,%rax), %xmm3      /* B[i,j] */
        vmulsd  (%r8,%rax), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5     /* fold into accB lane 0 */
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Ltail

.Lreduce:                               /* ---- horizontal sums ----------- */
        vextractf128 $1, %ymm4, %xmm2
        vaddpd  %xmm4, %xmm2, %xmm2     /* [s0+s2, s1+s3] */
        vhaddpd %xmm2, %xmm2, %xmm2     /* low 64 bits = dot(A[i,:], x) */
        vextractf128 $1, %ymm5, %xmm3
        vaddpd  %xmm5, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3     /* low 64 bits = dot(B[i,:], x) */
        vmulsd  %xmm8, %xmm2, %xmm2     /* alpha * (A*x)[i] */
        vmulsd  %xmm9, %xmm3, %xmm3     /* beta  * (B*x)[i] */
        vaddsd  %xmm3, %xmm2, %xmm2     /* y[i] */
        vmovsd  %xmm2, (%r9)
        addq    $8, %r9

        addq    %r11, %rsi              /* advance one row in A */
        addq    %r11, %rdx              /* advance one row in B */
        decq    %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
