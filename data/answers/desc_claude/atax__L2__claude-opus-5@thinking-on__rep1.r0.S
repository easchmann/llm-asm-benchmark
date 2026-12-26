/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n, row-major:  A[i*n + j]
 * x, y have n elements; tmp has m elements.
 *
 * Phase 1:  tmp[i] = sum_j A[i][j] * x[j]        (i = 0..m-1)
 * Phase 2:  y[j]   = 0                           (j = 0..n-1)
 * Phase 3:  y[j]  += tmp[i] * A[i][j]            (for all i, j)
 *
 * Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512).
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

        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

        movq    %rsi, %r12
        andq    $-8, %r12              /* n8 = n & ~7  : 8-wide trip count */
        movq    %rsi, %r13
        andq    $-4, %r13              /* n4 = n & ~3  : 4-wide trip count */

/* ------------------------------------------------------------------ */
/* Phase 1:  tmp = A * x                                              */
/* ------------------------------------------------------------------ */
        movq    %rdx, %r14             /* row pointer = A */
        xorq    %r15, %r15             /* i = 0 */

.Lrow:
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        xorq    %rbx, %rbx             /* j = 0 */

        testq   %r12, %r12
        je      .Ldot4
.Ldot8:
        vmovupd (%r14,%rbx,8), %ymm2
        vmovupd 32(%r14,%rbx,8), %ymm3
        vmulpd  (%rcx,%rbx,8), %ymm2, %ymm2
        vmulpd  32(%rcx,%rbx,8), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rbx
        cmpq    %r12, %rbx
        jb      .Ldot8

.Ldot4:
        vaddpd  %ymm1, %ymm0, %ymm0
        cmpq    %r13, %rbx
        jae     .Ldot_hsum
        vmovupd (%r14,%rbx,8), %ymm2
        vmulpd  (%rcx,%rbx,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rbx

.Ldot_hsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_tail:
        cmpq    %rsi, %rbx
        jae     .Ldot_store
        vmovsd  (%r14,%rbx,8), %xmm2
        vmulsd  (%rcx,%rbx,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rbx
        jmp     .Ldot_tail

.Ldot_store:
        vmovsd  %xmm0, (%r9,%r15,8)
        leaq    (%r14,%rsi,8), %r14    /* next row */
        incq    %r15
        cmpq    %rdi, %r15
        jb      .Lrow

/* ------------------------------------------------------------------ */
/* Phase 2:  y[0..n-1] = 0                                            */
/* ------------------------------------------------------------------ */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rbx, %rbx
        testq   %r13, %r13
        je      .Lzero1
.Lzero4:
        vmovupd %ymm0, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r13, %rbx
        jb      .Lzero4
.Lzero1:
        cmpq    %rsi, %rbx
        jae     .Lacc_init
        vmovsd  %xmm0, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lzero1

/* ------------------------------------------------------------------ */
/* Phase 3:  y += A^T * tmp   (rank-1 style row accumulation)         */
/* ------------------------------------------------------------------ */
.Lacc_init:
        movq    %rdx, %r14             /* row pointer = A */
        xorq    %r15, %r15             /* i = 0 */

.Lacc_row:
        vbroadcastsd (%r9,%r15,8), %ymm4   /* ymm4 = tmp[i] broadcast */
        xorq    %rbx, %rbx

        testq   %r12, %r12
        je      .Lacc4
.Lacc8:
        vmovupd (%r14,%rbx,8), %ymm2
        vmovupd 32(%r14,%rbx,8), %ymm3
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  (%r8,%rbx,8), %ymm2, %ymm2
        vaddpd  32(%r8,%rbx,8), %ymm3, %ymm3
        vmovupd %ymm2, (%r8,%rbx,8)
        vmovupd %ymm3, 32(%r8,%rbx,8)
        addq    $8, %rbx
        cmpq    %r12, %rbx
        jb      .Lacc8

.Lacc4:
        cmpq    %r13, %rbx
        jae     .Lacc1
        vmovupd (%r14,%rbx,8), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  (%r8,%rbx,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rbx,8)
        addq    $4, %rbx

.Lacc1:
        cmpq    %rsi, %rbx
        jae     .Lacc_next
        vmovsd  (%r14,%rbx,8), %xmm2
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  (%r8,%rbx,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lacc1

.Lacc_next:
        leaq    (%r14,%rsi,8), %r14
        incq    %r15
        cmpq    %rdi, %r15
        jb      .Lacc_row

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
