/*
 * atax -- PolyBench "atax" kernel
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 * System V AMD64 ABI:
 *   rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
 *
 * A is row-major (m x n): A[i][j] == A[i*n + j].
 *
 * Semantics:
 *   for (j = 0; j < n; ++j) y[j] = 0;
 *   for (i = 0; i < m; ++i) {
 *       tmp[i] = sum_j A[i][j] * x[j];
 *       for (j = 0; j < n; ++j) y[j] += A[i][j] * tmp[i];
 *   }
 *
 * Vectorised with AVX (128/256-bit), 4 doubles per YMM register.
 * Only unaligned-safe moves (vmovupd / vmovsd) are used because no
 * alignment of the arrays can be assumed.  No calls are made and no
 * callee-saved register is touched, so no stack frame is needed.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:

        /* -----------------------------------------------------------
         * 1) y[0 .. n-1] = 0
         * ----------------------------------------------------------- */
        vxorpd          %ymm0, %ymm0, %ymm0

        movq            %rsi, %r11
        shrq            $2, %r11                /* n / 4          */
        je              .Lzero_tail
        movq            %r8, %rax
.Lzero_vec:
        vmovupd         %ymm0, (%rax)
        addq            $32, %rax
        decq            %r11
        jnz             .Lzero_vec

.Lzero_tail:
        movq            %rsi, %r11
        andq            $3, %r11                /* n % 4          */
        je              .Lrows_begin
        movq            %rsi, %rax
        subq            %r11, %rax
        leaq            (%r8,%rax,8), %rax      /* first leftover */
.Lzero_scalar:
        vmovsd          %xmm0, (%rax)
        addq            $8, %rax
        decq            %r11
        jnz             .Lzero_scalar

.Lrows_begin:
        testq           %rdi, %rdi              /* m >= 1, but be safe */
        jz              .Ldone

        /* -----------------------------------------------------------
         * main loop over the rows of A
         *   rdi = rows left, rdx = A row pointer, r9 = tmp pointer
         *   rcx = x base (unchanged), r8 = y base (unchanged)
         * ----------------------------------------------------------- */
.Lrow:

        /* ---------------------------------------------------------
         * 2) tmp[i] = sum_j A[i][j] * x[j]
         *    ymm0..ymm3 : 4 vector accumulators (16 doubles/iter)
         *    xmm12      : scalar tail accumulator (lane 0 only)
         * --------------------------------------------------------- */
        vxorpd          %ymm0, %ymm0, %ymm0
        vxorpd          %ymm1, %ymm1, %ymm1
        vxorpd          %ymm2, %ymm2, %ymm2
        vxorpd          %ymm3, %ymm3, %ymm3
        vxorpd          %xmm12, %xmm12, %xmm12

        movq            %rdx, %r10              /* A walking pointer */
        movq            %rcx, %rax              /* x walking pointer */

        /* blocks of 16 doubles (4 YMM chunks) */
        movq            %rsi, %r11
        shrq            $4, %r11                /* n / 16 */
        je              .Ldot4_init

        .p2align 4
.Ldot16:
        vmovupd         0(%r10),  %ymm4
        vmovupd         0(%rax),  %ymm8
        vmulpd          %ymm8, %ymm4, %ymm4
        vaddpd          %ymm4, %ymm0, %ymm0

        vmovupd         32(%r10), %ymm5
        vmovupd         32(%rax), %ymm9
        vmulpd          %ymm9, %ymm5, %ymm5
        vaddpd          %ymm5, %ymm1, %ymm1

        vmovupd         64(%r10), %ymm6
        vmovupd         64(%rax), %ymm10
        vmulpd          %ymm10, %ymm6, %ymm6
        vaddpd          %ymm6, %ymm2, %ymm2

        vmovupd         96(%r10), %ymm7
        vmovupd         96(%rax), %ymm11
        vmulpd          %ymm11, %ymm7, %ymm7
        vaddpd          %ymm7, %ymm3, %ymm3

        addq            $128, %r10
        addq            $128, %rax
        decq            %r11
        jnz             .Ldot16

.Ldot4_init:
        movq            %rsi, %r11
        andq            $15, %r11
        shrq            $2, %r11                /* (n & 15) / 4 */
        je              .Ldot_scalar_init

        .p2align 4
.Ldot4:
        vmovupd         (%r10), %ymm4
        vmovupd         (%rax), %ymm8
        vmulpd          %ymm8, %ymm4, %ymm4
        vaddpd          %ymm4, %ymm0, %ymm0
        addq            $32, %r10
        addq            $32, %rax
        decq            %r11
        jnz             .Ldot4

.Ldot_scalar_init:
        movq            %rsi, %r11
        andq            $3, %r11                /* n & 3 */
        je              .Ldot_reduce

        .p2align 4
.Ldot1:
        vmovsd          (%r10), %xmm4
        vmulsd          (%rax), %xmm4, %xmm4    /* xmm4 = A[i][j] * x[j] */
        vaddsd          %xmm4, %xmm12, %xmm12
        addq            $8, %r10
        addq            $8, %rax
        decq            %r11
        jnz             .Ldot1

        /* horizontal reduction of ymm0..ymm3 (+ scalar tail) */
.Ldot_reduce:
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm4
        vaddpd          %xmm4, %xmm0, %xmm0     /* [a+b, c+d]        */
        vpermilpd       $1, %xmm0, %xmm4        /* swap the two lanes */
        vaddsd          %xmm4, %xmm0, %xmm0     /* full vector sum   */
        vaddsd          %xmm12, %xmm0, %xmm0    /* + scalar tail     */
        vmovsd          %xmm0, (%r9)            /* tmp[i] = sum      */

        /* ---------------------------------------------------------
         * 3) y[j] += A[i][j] * tmp[i]      for all j
         * --------------------------------------------------------- */
        vbroadcastsd    (%r9), %ymm12           /* ymm12 = tmp[i] (splatted) */
        movq            %rdx, %r10              /* A walking pointer */
        movq            %r8,  %rax              /* y walking pointer */

        movq            %rsi, %r11
        shrq            $2, %r11                /* n / 4 */
        je              .Laxpy_scalar_init

        .p2align 4
.Laxpy4:
        vmovupd         (%r10), %ymm4
        vmulpd          %ymm12, %ymm4, %ymm4    /* A[i][j:j+3] * t   */
        vaddpd          (%rax), %ymm4, %ymm4    /* + y[j:j+3]        */
        vmovupd         %ymm4, (%rax)
        addq            $32, %r10
        addq            $32, %rax
        decq            %r11
        jnz             .Laxpy4

.Laxpy_scalar_init:
        movq            %rsi, %r11
        andq            $3, %r11                /* n & 3 */
        je              .Lrow_next

        .p2align 4
.Laxpy1:
        vmovsd          (%r10), %xmm4
        vmulsd          %xmm12, %xmm4, %xmm4    /* A[i][j] * t       */
        vaddsd          (%rax), %xmm4, %xmm4    /* + y[j]            */
        vmovsd          %xmm4, (%rax)
        addq            $8, %r10
        addq            $8, %rax
        decq            %r11
        jnz             .Laxpy1

.Lrow_next:
        addq            $8, %r9                 /* tmp++             */
        leaq            (%rdx,%rsi,8), %rdx     /* A += n doubles    */
        decq            %rdi
        jnz             .Lrow

.Ldone:
        vzeroupper
        ret

        .size   atax, .-atax
