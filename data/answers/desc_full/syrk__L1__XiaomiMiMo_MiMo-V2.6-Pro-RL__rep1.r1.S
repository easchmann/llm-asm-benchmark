/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 *   for (i = 0; i < n; ++i)
 *       for (j = 0; j <= i; ++j) {
 *           double s = 0.0;
 *           for (k = 0; k < m; ++k)
 *               s += A[i*m + k] * A[j*m + k];
 *           C[i*n + j] = beta * C[i*n + j] + alpha * s;
 *       }
 *
 * System V AMD64: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *                 rdx = C, rcx = A          (C and A row-major)
 *
 * Register map
 *   rsi  = m (never changes)
 *   r12  = n
 *   r14  = 8*m              (row stride of A, in bytes)
 *   rbx  = &C[i][i]         (moved along the diagonal each row)
 *   r8   = pointer to A row i
 *   r13  = i+1              (number of inner iterations)
 *   r11  = inner loop counter
 *   r9   = pointer to A row j   (walks downwards: j = i, i-1, ... 0)
 *   r10  = &C[i][j]             (walks downwards together with r9)
 *   rdi  = outer loop counter
 *   rcx  = scatter index inside the dot product
 *   xmm14 = alpha,  xmm15 = beta
 *
 * Only "lower triangle / diagonal" of C is ever written.
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* ---- prologue: set up persistent registers ---- */
        vmovapd %xmm0, %xmm14              /* alpha */
        vmovapd %xmm1, %xmm15              /* beta  */

        movq    %rdi, %r12                 /* r12 = n               */
        movq    %rcx, %r8                  /* r8  = A row 0         */
        movq    %rdx, %rbx                 /* rbx = &C[0][0]        */
        movq    %rsi, %r14
        shlq    $3, %r14                   /* r14 = 8*m             */
        movq    $1, %r13                   /* r13 = i+1 = 1         */

        .p2align 4
.Louter:
        movq    %r8,  %r9                  /* A_j starts at row i   */
        movq    %rbx, %r10                 /* &C[i][j] starts j=i   */
        movq    %r13, %r11                 /* i+1 inner iterations  */

        .p2align 4
.Linner:
        /* =============== s = dot( A row i , A row j ) =============== */
        vxorpd  %ymm4,  %ymm4,  %ymm4
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7

        movq    %rsi, %rcx                 /* rcx = m (counted down) */
        cmpq    $32, %rcx
        jb      .Lrest32

        .p2align 4
.Lloop32:                                  /* 32 elements per turn    */
        subq    $32, %rcx
        vmovupd   (%r8,%rcx,8),   %ymm0
        vmovupd  32(%r8,%rcx,8),  %ymm1
        vmovupd  64(%r8,%rcx,8),  %ymm2
        vmovupd  96(%r8,%rcx,8),  %ymm3
        vmovupd   (%r9,%rcx,8),   %ymm8
        vmovupd  32(%r9,%rcx,8),  %ymm9
        vmovupd  64(%r9,%rcx,8),  %ymm10
        vmovupd  96(%r9,%rcx,8),  %ymm11
        vmulpd  %ymm8,   %ymm0, %ymm0
        vmulpd  %ymm9,   %ymm1, %ymm1
        vmulpd  %ymm10,  %ymm2, %ymm2
        vmulpd  %ymm11,  %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        cmpq    $32, %rcx
        jae     .Lloop32

.Lrest32:                                  /* rcx = m mod 32 left     */
        cmpq    $16, %rcx
        jb      .Lrest16
        subq    $16, %rcx
        vmovupd   (%r8,%rcx,8),  %ymm0
        vmovupd  32(%r8,%rcx,8), %ymm1
        vmovupd   (%r9,%rcx,8),  %ymm8
        vmovupd  32(%r9,%rcx,8), %ymm9
        vmulpd  %ymm8, %ymm0, %ymm0
        vmulpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5

.Lrest16:
        cmpq    $8, %rcx
        jb      .Lcombine
        subq    $8, %rcx
        vmovupd   (%r8,%rcx,8), %ymm0
        vmovupd   (%r9,%rcx,8), %ymm8
        vmulpd  %ymm8, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4

.Lcombine:                                 /* horizontal sum -> xmm4  */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vextractf128  $1, %ymm4, %xmm0
        vaddpd  %xmm0, %xmm4, %xmm4        /* [a0+a2 , a1+a3]       */
        vunpckhpd %xmm4, %xmm4, %xmm0      /* xmm0[0] = a1+a3       */
        vaddsd  %xmm0, %xmm4, %xmm4        /* xmm4[0] = sum         */

        /* scalar tail: rcx elements (indices 0 .. rcx-1)            */
        testq   %rcx, %rcx
        je      .Lupdate
        .p2align 4
.Ltail:
        subq    $1, %rcx
        vmovsd  (%r8,%rcx,8), %xmm0
        vmulsd  (%r9,%rcx,8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        testq   %rcx, %rcx
        jne     .Ltail

        /* =========== C[i][j] = beta*C[i][j] + alpha*s =========== */
.Lupdate:
        vmulsd  %xmm14, %xmm4, %xmm4       /* alpha * s           */
        vmovsd  (%r10), %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6       /* beta * C[i][j]      */
        vaddsd  %xmm4, %xmm6, %xmm6
        vmovsd  %xmm6, (%r10)

        /* ---- next column j-1 ---- */
        subq    %r14, %r9                  /* A row j-1           */
        subq    $8, %r10                   /* &C[i][j-1]          */
        decq    %r11
        jnz     .Linner

        /* ---- next row i+1 ---- */
        addq    %r14, %r8                  /* A row i+1           */
        leaq    8(%rbx,%r12,8), %rbx       /* &C[i+1][i+1]        */
        incq    %r13
        decq    %rdi
        jnz     .Louter

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk
