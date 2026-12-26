/*
 *  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B, double *tmp,
 *               const double *x, double *y)
 *
 *  System V AMD64 entry:
 *      rdi = n          xmm0 = alpha     xmm1 = beta
 *      rsi = A          rdx  = B         rcx  = tmp
 *      r8  = x          r9   = y
 *
 *  Matrices are row major: A[i][j] is at [rsi + i*n*8 + j*8], similarly for B.
 *
 *  The accumulation is kept strictly scalar (one element at a time, in the
 *  same left-to-right order as the C source, and with multiplication and
 *  addition kept separate, i.e. no FMA contraction).  This makes the result
 *  bit-for-bit identical to the reference code.  The two inner accumulators
 *  are independent, so their updates are interleaved to hide add latency.
 *
 *  Only SSE2 is used; no calls are made.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do          */
        jle     .Ldone

        movq    %rdi, %r11
        shlq    $3, %r11                /* r11 = 8*n : row stride           */
        xorq    %rax, %rax              /* rax = i = 0                      */

        .p2align 4
.Lrow:
        pxor    %xmm2, %xmm2            /* tmp[i] accumulator = +0.0        */
        pxor    %xmm3, %xmm3            /* y[i]   accumulator = +0.0        */
        xorq    %r10, %r10              /* r10 = j = 0                      */

        .p2align 4
.Linner:
        movsd   (%r8,%r10,8), %xmm5     /* xmm5 = x[j]                      */
        movsd   (%rsi,%r10,8), %xmm4    /* xmm4 = A[i][j]                   */
        mulsd   %xmm5, %xmm4            /* xmm4 = A[i][j] * x[j]            */
        addsd   %xmm2, %xmm4            /*        + tmp   (order preserved) */
        movapd  %xmm4, %xmm2            /* tmp accumulator = result         */

        movsd   (%rdx,%r10,8), %xmm6    /* xmm6 = B[i][j]                   */
        mulsd   %xmm5, %xmm6            /* xmm6 = B[i][j] * x[j]            */
        addsd   %xmm3, %xmm6            /*        + y                      */
        movapd  %xmm6, %xmm3            /* y accumulator = result           */

        addq    $1, %r10
        cmpq    %rdi, %r10
        jb      .Linner

        movsd   %xmm2, (%rcx)           /* tmp[i] = accumulated value       */

        movapd  %xmm0, %xmm4            /* xmm4 = alpha                     */
        mulsd   %xmm2, %xmm4            /* xmm4 = alpha * tmp[i]            */
        movapd  %xmm1, %xmm6            /* xmm6 = beta                      */
        mulsd   %xmm3, %xmm6            /* xmm6 = beta * y[i]               */
        addsd   %xmm6, %xmm4            /* (alpha*tmp) + (beta*y)           */
        movsd   %xmm4, (%r9)            /* y[i] = result                    */

        addq    %r11, %rsi              /* A  += n elements                 */
        addq    %r11, %rdx              /* B  += n elements                 */
        addq    $8, %rcx                /* tmp++                            */
        addq    $8, %r9                 /* y++                              */
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lrow

.Ldone:
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
