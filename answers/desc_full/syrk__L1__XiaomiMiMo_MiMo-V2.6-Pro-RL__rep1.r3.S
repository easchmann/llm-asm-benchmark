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
 * System V AMD64:  rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *                  rdx = C, rcx = A
 *   C : n x n, A : n x m, both row-major.
 *   Only entries with j <= i are written.
 *
 * Register map
 *   rsi   = m                       (never modified)
 *   rdi   = outer loop counter      (rows remaining: n, n-1, ..., 1)
 *   r15   = n
 *   r13   = 8*m                     (row stride of A, in bytes)
 *   r12   = &C[i][i]                (walks up the diagonal)
 *   r8    = pointer to A row i
 *   r9    = pointer to A row j      (goes backwards: i, i-1, ..., 0)
 *   r10   = &C[i][j]                (goes backwards together with r9)
 *   r11   = i+1                     (inner iteration count)
 *   rbx   = number of k's still left in the dot product
 *   xmm12 = scalar tail sum of the dot product
 *   xmm14 = alpha      xmm15 = beta
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15

        /* ---- prologue ---- */
        vmovapd %xmm0, %xmm14              /* alpha */
        vmovapd %xmm1, %xmm15              /* beta  */

        movq    %rdi, %r15                 /* r15 = n              */
        movq    %rdx, %r12                 /* r12 = &C[0][0]       */
        movq    %rcx, %r8                  /* r8  = A row 0        */
        movq    %rsi, %r13
        shlq    $3, %r13                   /* r13 = 8*m            */

        .p2align 4
.Louter:
        /* r11 = i+1 columns of row i (j = i .. 0).
         * Current row index i = n - rdi = r15 - rdi.            */
        movq    %r15, %r11
        subq    %rdi, %r11                 /* r11 = i             */
        incq    %r11                       /* r11 = i+1           */

        movq    %r8,  %r9                  /* A row j starts at i  */
        movq    %r12, %r10                 /* &C[i][j] at the diag */

        .p2align 4
.Linner:
        /* ============ s = dot(A row i, A row j) ============ */
        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %xmm12, %xmm12, %xmm12

        movq    %rsi, %rbx                 /* rbx = m (counted down) */
        cmpq    $16, %rbx
        jb      .Ltail4

        .p2align 4
.Lloop16:                                  /* 16 k's per turn       */
        subq    $16, %rbx                  /* k indices rbx..rbx+15 */
        vmovupd   (%r8,%rbx,8),   %ymm4
        vmovupd  32(%r8,%rbx,8),  %ymm5
        vmovupd  64(%r8,%rbx,8),  %ymm6
        vmovupd  96(%r8,%rbx,8),  %ymm7
        vmovupd   (%r9,%rbx,8),   %ymm8
        vmovupd  32(%r9,%rbx,8),  %ymm9
        vmovupd  64(%r9,%rbx,8),  %ymm10
        vmovupd  96(%r9,%rbx,8),  %ymm11
        vmulpd  %ymm8,  %ymm4, %ymm4
        vmulpd  %ymm9,  %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        cmpq    $16, %rbx
        jae     .Lloop16

.Ltail4:
        cmpq    $4, %rbx
        jb      .Ltail1
        .p2align 4
.Lloop4:                                   /* 4 k's per turn        */
        subq    $4, %rbx                   /* k indices rbx..rbx+3  */
        vmovupd  (%r8,%rbx,8), %ymm4
        vmovupd  (%r9,%rbx,8), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        cmpq    $4, %rbx
        jae     .Lloop4

.Ltail1:                                   /* one k per turn        */
        testq   %rbx, %rbx
        je      .Lreduce
        .p2align 4
.Ltail1_loop:
        decq    %rbx
        vmovsd  (%r8,%rbx,8), %xmm4
        vmulsd  (%r9,%rbx,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm12, %xmm12
        testq   %rbx, %rbx
        jne     .Ltail1_loop

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128  $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0        /* [a0+a2 , a1+a3]       */
        vunpckhpd %xmm0, %xmm0, %xmm4      /* xmm4[0] = a1+a3       */
        vaddsd  %xmm4, %xmm0, %xmm0        /* s = a0+a1+a2+a3       */
        vaddsd  %xmm12, %xmm0, %xmm0       /* plus scalar tail      */

        /* ============ C[i][j] = beta*C[i][j] + alpha*s ============ */
        vmulsd  %xmm14, %xmm0, %xmm0       /* alpha * s             */
        vmovsd  (%r10), %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6       /* beta * C[i][j]        */
        vaddsd  %xmm0, %xmm6, %xmm6
        vmovsd  %xmm6, (%r10)

        /* ---- next column j-1 ---- */
        subq    %r13, %r9                  /* A row j-1             */
        subq    $8, %r10                   /* &C[i][j-1]            */
        decq    %r11
        jnz     .Linner

        /* ---- next row i+1 ---- */
        addq    %r13, %r8                  /* A row i+1             */
        leaq    8(%r12,%r15,8), %r12       /* &C[i+1][i+1]          */
        decq    %rdi
        jnz     .Louter

        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
