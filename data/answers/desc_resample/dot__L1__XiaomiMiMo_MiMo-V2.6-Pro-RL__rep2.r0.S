/* dot:  double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx,  return -> %xmm0
 *
 * The products are formed first and the sums are accumulated strictly in
 * increasing index order, so the result is bit-identical to the sequential
 * C loop  for (i = 0; i < n; ++i) s += x[i] * y[i];
 *
 * The 4x unrolled loop only hoists the loads and multiplies off the serial
 * addsd chain; the update order of 's' itself never changes.  SSE2 is all
 * that is required anywhere below (scalar SSE2 sub-ISA), so it runs on any
 * x86-64 CPU.  No calls, no assumptions on n (handled for every n >= 1).
 */

        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        xorps   %xmm0, %xmm0            /* s = 0.0                */
        xorl    %ecx, %ecx              /* i = 0                  */

        movq    %rdi, %r8               /* r8 = n                 */
        cmpq    $4, %r8
        jb      .Ltail                  /* n < 4 -> scalar loop   */
        andq    $-4, %r8                /* r8 = 4 * (n / 4)       */

        .align  16
.Lloop4:
        /* four products computed ahead of the accumulating adds       */
        movsd   (%rsi,%rcx,8), %xmm1    /* x[i+0]                 */
        mulsd   (%rdx,%rcx,8), %xmm1    /* x[i+0] * y[i+0]        */
        movsd   8(%rsi,%rcx,8), %xmm2   /* x[i+1]                 */
        mulsd   8(%rdx,%rcx,8), %xmm2   /* x[i+1] * y[i+1]        */
        movsd   16(%rsi,%rcx,8), %xmm3  /* x[i+2]                 */
        mulsd   16(%rdx,%rcx,8), %xmm3  /* x[i+2] * y[i+2]        */
        movsd   24(%rsi,%rcx,8), %xmm4  /* x[i+3]                 */
        mulsd   24(%rdx,%rcx,8), %xmm4  /* x[i+3] * y[i+3]        */

        /* s is updated in the program order i, i+1, i+2, i+3        */
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lloop4

        cmpq    %rdi, %rcx              /* anything left?         */
        jae     .Ldone

        /* remainder elements (0..3 of them)                        */
        .align  16
.Ltail:
        movsd   (%rsi,%rcx,8), %xmm1
        mulsd   (%rdx,%rcx,8), %xmm1
        addsd   %xmm1, %xmm0

        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jb      .Ltail

.Ldone:
        ret                             /* result already in %xmm0 */
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
