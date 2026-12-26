/*
 *  double dot(long n, const double *x, const double *y);
 *
 *  System V AMD64 ABI inputs:  n = %rdi, x = %rsi, y = %rdx
 *  Return value:               %xmm0
 *
 *  Computes exactly what the specification defines:
 *
 *      s = 0.0;
 *      for (i = 0; i < n; i++)
 *          s = s + x[i] * y[i];
 *
 *  Each product is rounded once and the additions are performed strictly in
 *  the order i = 0 .. n-1, so the result is bit-for-bit identical to that
 *  definition (SIMD would re-associate the additions and change the rounding).
 *
 *  Only SSE2 is used (mandatory on x86-64, hence also safe on any target that
 *  would have accepted AVX/AVX2 code here).  Nothing is called, no callee-saved
 *  register is touched, hence no prologue/epilogue is required.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        xorpd   %xmm0, %xmm0            /* s = 0.0                      */
        movq    %rdi, %rcx              /* rcx = remaining count        */

        /* consume one element first if n is odd, so the main loop can
           process two elements (16 bytes) per iteration                */
        testb   $1, %cl
        jz      .Leven

        movsd   (%rsi), %xmm1           /* p = x[i]                     */
        mulsd   (%rdx), %xmm1           /* p *= y[i]                    */
        addsd   %xmm1, %xmm0            /* s += p                       */
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx

.Leven:
        testq   %rcx, %rcx
        jz      .Ldone

        leaq    (%rsi,%rcx,8), %r8      /* end pointer (exclusive)      */

        .p2align 4
.Lloop:
        movsd   (%rsi), %xmm1
        mulsd   (%rdx), %xmm1
        addsd   %xmm1, %xmm0            /* s += x[i]   * y[i]           */
        movsd   8(%rsi), %xmm1
        mulsd   8(%rdx), %xmm1
        addsd   %xmm1, %xmm0            /* s += x[i+1] * y[i+1]         */

        addq    $16, %rsi
        cmpq    %r8, %rsi
        jb      .Lloop

.Ldone:
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
