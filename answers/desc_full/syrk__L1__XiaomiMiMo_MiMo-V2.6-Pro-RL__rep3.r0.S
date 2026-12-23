/*
 *  syrk
 *
 *  void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 *  C (n x n) and A (n x m) are stored row major.  Only the lower triangle
 *  of C is updated:
 *
 *      for i = 0 .. n-1
 *          for j = 0 .. i
 *              C[i][j] = beta * C[i][j] + alpha * sum(k=0..m-1) A[i][k]*A[j][k]
 *
 *  System V AMD64 ABI:
 *      rdi = n          rsi = m       xmm0 = alpha      xmm1 = beta
 *      rdx = C          rcx = A
 *
 *  Register usage:
 *      r12 = base address of A          (callee-saved; saved and restored)
 *      rax = i   (row of C and A)
 *      r11 = j   (column of C)
 *      r8  = &A[i][0]
 *      r10 = &A[j][0]
 *      r9  = &C[i][0]
 *      rcx = k   (column of A) / scratch
 *      rdx = scratch
 *      xmm0, xmm1 = alpha, beta (never modified)
 *      ymm2/ymm3 = vector accumulators, xmm6 = scalar tail accumulator
 *      xmm7 = dot product / result value
 *
 *  Only SSE2 / AVX / AVX2 code is used (no FMA, no AVX-512) and no other
 *  function is called, so the stack frame is kept trivial.
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %r12
        movq    %rcx, %r12              /* r12 = A                     */
        testq   %rdi, %rdi
        jle     .Lret                   /* nothing to do if n <= 0     */

        movq    %rdx, %r9               /* r9  = &C[0][0]              */
        movq    %r12, %r8               /* r8  = &A[0][0]              */
        xorl    %eax, %eax              /* i = 0                       */

.Lrow_loop:
        movq    %r12, %r10              /* row j restarts at A row 0   */
        xorl    %r11d, %r11d            /* j = 0                       */

.Lcol_loop:
        /*
         *  dot = sum(k=0..m-1) A[i][k] * A[j][k]
         *  8 doubles per vectorised iteration, 2 accumulators, then a
         *  scalar loop for the (at most 7) remaining elements.
         */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rcx, %rcx              /* k = 0                       */
        movq    %rsi, %rdx
        subq    $8, %rdx                /* kmax = m - 8                */
        js      .Lvec_done              /* m < 8: no vectorised pass   */

.Lvec_loop:
        vmovupd (%r8,%rcx,8),     %ymm4
        vmovupd (%r10,%rcx,8),    %ymm5
        vmulpd  %ymm5, %ymm4,     %ymm4
        vaddpd  %ymm4, %ymm2,     %ymm2
        vmovupd 32(%r8,%rcx,8),   %ymm4
        vmovupd 32(%r10,%rcx,8),  %ymm5
        vmulpd  %ymm5, %ymm4,     %ymm4
        vaddpd  %ymm4, %ymm3,     %ymm3
        addq    $8, %rcx
        cmpq    %rdx, %rcx
        jle     .Lvec_loop              /* while k <= m-8              */

.Lvec_done:
        vxorpd  %xmm6, %xmm6, %xmm6
.Lrem_loop:
        cmpq    %rsi, %rcx
        jge     .Lrem_done              /* while k < m                 */
        vmovsd  (%r8,%rcx,8),   %xmm4
        vmovsd  (%r10,%rcx,8),  %xmm5
        vmulsd  %xmm5, %xmm4,   %xmm4
        vaddsd  %xmm4, %xmm6,   %xmm6
        addq    $1, %rcx
        jmp     .Lrem_loop
.Lrem_done:

        /* horizontal reduction of the four lane sums -> xmm7 */
        vaddpd      %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm4
        vaddpd      %xmm2, %xmm4, %xmm7
        vunpckhpd   %xmm7, %xmm7, %xmm4
        vaddsd      %xmm7, %xmm4, %xmm7
        vaddsd      %xmm6, %xmm7, %xmm7     /* xmm7 = dot              */

        /* C[i][j] = beta * C[i][j] + alpha * dot */
        vmulsd  %xmm7, %xmm0, %xmm7         /* alpha * dot             */
        vmovsd  (%r9,%r11,8), %xmm4          /* C[i][j]                 */
        vmulsd  %xmm4, %xmm1, %xmm4         /* beta * C[i][j]          */
        vaddsd  %xmm4, %xmm7, %xmm7
        vmovsd  %xmm7, (%r9,%r11,8)

        /* next column j ; r10 ends up on A row j+1 */
        addq    $1, %r11
        leaq    (%r10,%rsi,8), %r10
        cmpq    %r11, %rax
        jae     .Lcol_loop                  /* while j <= i            */

        /* next row of C and A */
        leaq    (%r8,%rsi,8), %r8           /* A row i+1               */
        leaq    (%r9,%rdi,8), %r9           /* C row i+1               */
        addq    $1, %rax
        cmpq    %rax, %rdi
        ja      .Lrow_loop                  /* while i < n             */

.Lret:
        popq    %r12
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
