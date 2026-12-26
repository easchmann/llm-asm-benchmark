/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * Lower triangle of C (j <= i) :  C[i][j] = alpha * (A[i] . A[j]) + beta * C[i][j]
 * Entries with j > i are never touched.  C is n x n, A is n x m, both row-major.
 *
 * System V AMD64:  n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1,
 *                  C = %rdx, A = %rcx
 *
 * Registers:
 *   rdi = n                       rsi = m (untouched)
 *   rdx = i (counter)             rcx = A (base of A)
 *   r8  = &A[i][0]                r9  = &C[i][0]
 *   r10 = &A[j][0]                r11 = j
 *   rax = k                       rbx = m & ~7 (8-wide loop bound), callee-saved
 *   ymm2/ymm4 = vector accumulators, ymm3/ymm5 = temporaries
 *   xmm6 = scalar tail accumulator (kept separate: vaddsd would clear ymm2[255:64])
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx

        movq    %rsi, %rbx
        andq    $-8, %rbx              /* rbx = m & ~7: fold length of the wide loop */

        movq    %rdx, %r9              /* r9  = &C[0][0]   */
        xorl    %edx, %edx             /* i = 0            */
        movq    %rcx, %r8              /* r8  = &A[0][0]   */

.Li_loop:
        movq    %rcx, %r10             /* r10 = &A[j][0], j restarts at 0 */
        xorl    %r11d, %r11d

.Lj_loop:
        /* ---------- d = sum_k A[i][k] * A[j][k] ---------- */
        vpxor   %ymm2, %ymm2, %ymm2    /* vector accumulators           */
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm6, %ymm6, %ymm6    /* scalar tail accumulator       */
        xorl    %eax, %eax             /* k = 0                         */

        testq   %rbx, %rbx
        jz      .Lvec_tail

        .p2align 4
.Lk_loop:
        vmovupd (%r8,%rax,8),   %ymm3
        vmulpd  (%r10,%rax,8),  %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd 32(%r8,%rax,8), %ymm5
        vmulpd  32(%r10,%rax,8),%ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $8, %rax
        cmpq    %rbx, %rax
        jb      .Lk_loop

.Lvec_tail:                             /* one 4-wide block when (m & 4) != 0 */
        testq   $4, %rsi
        jz      .Lscalar
        vmovupd (%r8,%rax,8),  %ymm3
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax

.Lscalar:                               /* remaining k = m & 3 (or fewer) */
        cmpq    %rsi, %rax
        jae     .Lreduce
.Lk_tail:
        vmovsd  (%r8,%rax,8),  %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6
        addq    $1, %rax
        cmpq    %rsi, %rax
        jb      .Lk_tail

.Lreduce:                               /* horizontal reduction of the 4 lanes */
        vaddpd   %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd   %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd   %xmm3, %xmm2, %xmm2
        vaddsd   %xmm6, %xmm2, %xmm2    /* xmm2[63:0] = d */

        /* ---------- C[i][j] = beta * C[i][j] + alpha * d ---------- */
        vmovsd  (%r9,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3    /* beta * C[i][j]  */
        vmulsd  %xmm0, %xmm2, %xmm2    /* alpha * d       */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)

        /* next j (j <= i) */
        addq    $1, %r11
        leaq    (%r10,%rsi,8), %r10    /* r10 += 8*m      */
        cmpq    %rdx, %r11
        jbe     .Lj_loop

        /* next i (i < n) */
        addq    $1, %rdx
        leaq    (%r8,%rsi,8), %r8      /* r8 += 8*m       */
        leaq    (%r9,%rdi,8), %r9      /* r9 += 8*n       */
        cmpq    %rdi, %rdx
        jb      .Li_loop

        vzeroupper
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
