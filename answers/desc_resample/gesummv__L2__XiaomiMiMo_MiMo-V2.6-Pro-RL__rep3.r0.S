/* ---------------------------------------------------------------------------
 * gesummv.S
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y);
 *
 * Computes:   y = alpha * A * x + beta * B * x
 *
 *   A, B : n x n matrices, row-major (element (i,j) at index i*n + j)
 *   tmp, x, y : vectors of length n
 *   tmp : scratch space (here it holds the intermediate vector A*x)
 *   y   : output only
 *
 * GNU as, AT&T syntax, x86-64, System V AMD64 ABI, no external calls.
 *
 * The implementation is written with baseline SSE2 scalar FP (the ISA that is
 * guaranteed to exist on every x86-64 CPU, and a strict subset of the allowed
 * AVX/AVX2 sets), so it runs on any x86-64 machine.  The two dot products are
 * accumulated strictly in increasing j order, so the results are those of a
 * straightforward sequential implementation of the same formula.
 * ---------------------------------------------------------------------------
 */

        .text
        .p2align 4, 0x90
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* Arguments (System V AMD64):
         *   rdi  = n
         *   xmm0 = alpha
         *   xmm1 = beta
         *   rsi  = A
         *   rdx  = B
         *   rcx  = tmp
         *   r8   = x
         *   r9   = y
         *
         * Scratch registers used: rax (row length in bytes), r10 (byte offset).
         * xmm2 = s1 (A*x accumulator), xmm3 = s2 (B*x accumulator), xmm4-6 tmp.
         * No callee-saved registers are touched, no function is called.
         */
        test    %rdi, %rdi              /* n <= 0 -> nothing to do          */
        jle     .Lexit

        lea     (,%rdi,8), %rax         /* rax = 8*n = bytes per matrix row
                                         *           and bytes length of x   */

        /* ---- loop over rows i = 0 .. n-1 ------------------------------- */
.Lrow:
        xorpd   %xmm2, %xmm2            /* s1 = 0.0  (row of A . x)         */
        xorpd   %xmm3, %xmm3            /* s2 = 0.0  (row of B . x)         */
        xor     %r10d, %r10d            /* k = 0, byte offset of column j   */

        /* ---- inner loop over j = 0 .. n-1 ------------------------------ */
.Lcol:
        movsd   (%r8,%r10), %xmm4       /* t = x[j]                          */
        movsd   (%rsi,%r10), %xmm5      /* A[i][j]                           */
        mulsd   %xmm4, %xmm5            /* A[i][j] * x[j]                    */
        addsd   %xmm5, %xmm2            /* s1 += A[i][j] * x[j]              */
        movsd   (%rdx,%r10), %xmm6      /* B[i][j]                           */
        mulsd   %xmm4, %xmm6            /* B[i][j] * x[j]                    */
        addsd   %xmm6, %xmm3            /* s2 += B[i][j] * x[j]              */
        add     $8, %r10
        cmp     %rax, %r10
        jb      .Lcol

        /* ---- finish row i ---------------------------------------------- */
        movsd   %xmm2, (%rcx)           /* tmp[i] = s1 = (A*x)[i]            */
        mulsd   %xmm0, %xmm2            /* alpha * s1                        */
        mulsd   %xmm1, %xmm3            /* beta  * s2                        */
        addsd   %xmm3, %xmm2            /* alpha*tmp[i] + beta*s2            */
        movsd   %xmm2, (%r9)            /* y[i]                              */

        add     %rax, %rsi              /* A  += n   (next row)              */
        add     %rax, %rdx              /* B  += n   (next row)              */
        add     $8, %rcx                /* tmp++                             */
        add     $8, %r9                 /* y++                               */
        dec     %rdi
        jnz     .Lrow

.Lexit:
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
