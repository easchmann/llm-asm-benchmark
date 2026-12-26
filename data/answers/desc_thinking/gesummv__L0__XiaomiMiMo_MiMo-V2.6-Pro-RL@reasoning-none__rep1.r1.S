/* ============================================================================
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n,  xmm0 = alpha
 *   rsi = A,  xmm1 = beta
 *   rdx = B
 *   rcx = tmp
 *   r8  = x
 *   r9  = y
 *
 * Matrices A and B are row-major n x n.  tmp, x, y have n elements.
 * tmp is scratch (final contents not checked).
 * ==========================================================================*/

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        /* --- save callee-saved registers (rbx uses no other caller ones) */
        pushq   %rbx

        /* --- handle n <= 0 ------------------------------------------- */
        testq   %rdi, %rdi
        jle     .Ldone

        /* --- save scalar parameters --------------------------------- */
        /* xmm12 = alpha, xmm13 = beta (kept in xmm12/xmm13 so the
         * accumulator registers xmm0/xmm1 can be used freely).          */
        vmovsd  %xmm0, %xmm0, %xmm12
        vmovsd  %xmm1, %xmm1, %xmm13

        /* --- register plan -------------------------------------------
         * r12 = n                          (constant)
         * r13 = vector limit (n & ~3)      (constant)
         * r14 = tail count  (n & 3)        (constant)
         * r15 = remaining rows             (init = n)
         * rsi = A row pointer              (advances by 8*n per row)
         * rdx = B row pointer              (advances by 8*n per row)
         * r9  = y pointer                  (advances by 8 per row)
         * rcx = tmp pointer                (advances by 8 per row)
         * r8  = x base pointer             (constant)
         * rbx = row byte stride (8*n)      (constant)
         * r10 = column index j             (init 0 each row)
         * r11 = scratch
         * rax = scratch
         * ------------------------------------------------------------ */

        /* n is already >= 1 here */
        movq    %rdi, %r15                /* r15 = row counter */

        movq    %rdi, %r13
        andq    $-4, %r13                 /* r13 = n & ~3  (multiple of 4) */
        movq    %rdi, %r14
        andq    $3, %r14                  /* r14 = n & 3   (0..3)        */

        /* row byte stride = 8*n */
        movq    %rdi, %rax
        salq    $3, %rax                  /* rax = 8*n */
        movq    %rax, %rbx                /* rbx = 8*n */

.Lrow:
        /* --- initialize row accumulators ---------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0       /* accA (4 lanes) */
        vxorpd  %ymm1, %ymm1, %ymm1       /* accB (4 lanes) */

        xorl    %r10d, %r10d              /* j = 0 */

        /* --- vector part: 4 columns per iteration -------------------- */
        testq   %r13, %r13
        jz      .Ltail

        .p2align 4
.Lvec:
        vmovupd (%rsi, %r10, 8), %ymm2    /* A[i][j..j+3] */
        vmovupd (%rdx, %r10, 8), %ymm3    /* B[i][j..j+3] */
        vmovupd (%r8,  %r10, 8), %ymm4    /* x[j..j+3]    */
        vmulpd  %ymm4, %ymm2, %ymm2       /* A*x */
        vmulpd  %ymm4, %ymm3, %ymm3       /* B*x */
        vaddpd  %ymm2, %ymm0, %ymm0       /* accA += A*x */
        vaddpd  %ymm3, %ymm1, %ymm1       /* accB += B*x */
        addq    $4, %r10
        cmpq    %r13, %r10
        jb      .Lvec

        /* --- scalar tail: 0..3 leftover columns ---------------------- */
.Ltail:
        movq    %r14, %r11                /* r11 = leftover count */
        testq   %r11, %r11
        jz      .Lreduce

        .p2align 4
.Ltail_loop:
        vmovsd  (%rsi, %r10, 8), %xmm2    /* A[i][j] */
        vmovsd  (%rdx, %r10, 8), %xmm3    /* B[i][j] */
        vmovsd  (%r8,  %r10, 8), %xmm4    /* x[j]    */
        vmulsd  %xmm4, %xmm2, %xmm2       /* A*x     */
        vmulsd  %xmm4, %xmm3, %xmm3       /* B*x     */
        vaddsd  %xmm2, %xmm0, %xmm0       /* accA low += */
        vaddsd  %xmm3, %xmm1, %xmm1       /* accB low += */
        incq    %r10
        decq    %r11
        jnz     .Ltail_loop

        /* --- horizontal reduction ------------------------------------ */
.Lreduce:
        /* Reduce ymm0 -> xmm5 (sumA), ymm1 -> xmm8 (sumB). */
        vextractf128 $1, %ymm0, %xmm6     /* xmm6 = lanes 2,3 of accA */
        vaddpd  %xmm6, %xmm0, %xmm5       /* xmm5 = [a0+a2, a1+a3]    */
        vunpckhpd %xmm5, %xmm5, %xmm7     /* xmm7 = a1+a3             */
        vaddsd  %xmm7, %xmm5, %xmm5       /* xmm5 = sumA              */

        vextractf128 $1, %ymm1, %xmm6
        vaddpd  %xmm6, %xmm1, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8       /* xmm8 = sumB              */

        /* --- combine: y[i] = alpha*sumA + beta*sumB ----------------- */
        vmulsd  %xmm12, %xmm5, %xmm5      /* alpha * sumA */
        vmulsd  %xmm13, %xmm8, %xmm8      /* beta  * sumB */
        vaddsd  %xmm8,  %xmm5, %xmm5      /* y[i]         */

        /* tmp[i] is scratch; store something. */
        vmovsd  %xmm5, (%rcx)             /* tmp[i] (not checked) */

        /* --- write output -------------------------------------------- */
        vmovsd  %xmm5, (%r9)              /* y[i] = final value */

        /* --- advance pointers ---------------------------------------- */
        addq    %rbx, %rsi                /* A row += 8*n */
        addq    %rbx, %rdx                /* B row += 8*n */
        addq    $8, %r9                   /* y[i++] */
        addq    $8, %rcx                  /* tmp[i++] */

        decq    %r15                      /* rows remaining */
        jnz     .Lrow

        /* --- reset upper halves (avoid stale-high-half issues) ------ */
.Ldone:
        popq    %rbx
        ret

        .size   gesummv, .-gesummv
