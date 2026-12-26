/*
 *  double dot(long n, const double *x, const double *y);
 *
 *  x86-64 SysV:  n in rdi, x in rsi, y in rdx, result in xmm0.
 *
 *  Computes sum_{i=0}^{n-1} x[i]*y[i] using the exact same left-to-right
 *  accumulation order as the naive C loop, so the result is bit-for-bit
 *  identical to:
 *
 *      double s = 0.0;
 *      for (long i = 0; i < n; i++) s += x[i] * y[i];
 *      return s;
 *
 *  The body is unrolled 4x so that the loads/multiplies of a block can be
 *  issued back-to-back while the additions keep their required sequential
 *  order.  Only SSE2 scalar instructions are used, so this runs on any
 *  x86-64 CPU.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        xorpd   %xmm0, %xmm0            /* sum = 0.0                         */
        xorl    %eax, %eax              /* i   = 0                           */

        movq    %rdi, %r8               /* r8  = n                           */
        movq    %rdi, %rcx
        andq    $-4, %rcx               /* rcx = n & ~3  (loop limit)        */
        jz      .Ltail                  /* fewer than 4 elements             */

        .p2align 4
.Lloop4:
        movsd   0(%rsi,%rax,8), %xmm1
        mulsd   0(%rdx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0            /* sum += x[i]*y[i]                  */

        movsd   8(%rsi,%rax,8), %xmm1
        mulsd   8(%rdx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0

        movsd   16(%rsi,%rax,8), %xmm1
        mulsd   16(%rdx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0

        movsd   24(%rsi,%rax,8), %xmm1
        mulsd   24(%rdx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0

        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4

.Ltail:
        cmpq    %r8, %rax
        jae     .Ldone

        .p2align 4
.Lloop1:
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   (%rdx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        addq    $1, %rax
        cmpq    %r8, %rax
        jb      .Lloop1

.Ldone:
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
