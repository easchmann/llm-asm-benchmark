/* gesummv: y = alpha*(A*x) + beta*(B*x), with tmp = A*x as scratch.
 *
 * System V AMD64 calling convention:
 *   rdi  = n (long)
 *   xmm0 = alpha (double)
 *   xmm1 = beta  (double)
 *   rsi  = A (const double *, n x n row-major)
 *   rdx  = B (const double *, n x n row-major)
 *   rcx  = tmp (double *, n elements, scratch)
 *   r8   = x  (const double *, n elements)
 *   r9   = y  (double *, n elements, output)
 *
 * Uses AVX (256-bit) only.  No calls, fully self-contained.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    movq    %rdi, %rbp
    andq    $-8, %rbp               /* rbp = n & ~7  (bound of 8-wide loop)  */
    movq    %rdi, %r12
    andq    $-4, %r12               /* r12 = n & ~3  (bound of 4-wide step)  */
    movq    %rsi, %r10              /* r10 = &A[i][0], advanced 8*n per row  */
    movq    %rdx, %r11              /* r11 = &B[i][0], advanced 8*n per row  */
    xorl    %eax, %eax              /* rax = i = 0                           */

.Louter:
    cmpq    %rax, %rdi
    jle     .Ldone                  /* exit when i >= n                      */

    vxorpd  %ymm2, %ymm2, %ymm2     /* tmp partial sums 1                    */
    vxorpd  %ymm3, %ymm3, %ymm3     /* tmp partial sums 2                    */
    vxorpd  %ymm4, %ymm4, %ymm4     /* y   partial sums 1                    */
    vxorpd  %ymm5, %ymm5, %ymm5     /* y   partial sums 2                    */
    xorl    %ebx, %ebx              /* rbx = j = 0                           */

    /* ---- 8-wide main loop: handles j in [0, n & ~7) ---- */
.Lloop8:
    cmpq    %rbx, %rbp
    jle     .Lloop4                 /* exit when j >= n8                     */
    vmovupd (%r8,%rbx,8), %ymm6     /* x[j .. j+3]                           */
    vmovupd 32(%r8,%rbx,8), %ymm7   /* x[j+4 .. j+7]                         */
    vmulpd  (%r10,%rbx,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2     /* tmp += A[i][j..j+3] * x[j..j+3]       */
    vmulpd  (%r11,%rbx,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4     /* y   += B[i][j..j+3] * x[j..j+3]       */
    vmulpd  32(%r10,%rbx,8), %ymm7, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3     /* tmp += A[i][j+4..j+7] * x[j+4..j+7]   */
    vmulpd  32(%r11,%rbx,8), %ymm7, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5     /* y   += B[i][j+4..j+7] * x[j+4..j+7]   */
    addq    $8, %rbx
    jmp     .Lloop8

    /* ---- 4-wide step: executes at most once ---- */
.Lloop4:
    cmpq    %rbx, %r12
    jle     .Lreduce                /* exit when j >= n4                     */
    vmovupd (%r8,%rbx,8), %ymm6
    vmulpd  (%r10,%rbx,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%r11,%rbx,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $4, %rbx
    jmp     .Lloop4

    /* ---- horizontal reductions -> scalar sums in xmm2 (tmp), xmm4 (y) ---- */
.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2     /* xmm2[0] = sum of tmp products so far  */

    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4     /* xmm4[0] = sum of y products so far    */

    /* ---- scalar tail: handles the remaining (n & 3) elements ---- */
.Ltail:
    cmpq    %rbx, %rdi
    jle     .Lstore                 /* exit when j >= n                      */
    vmovsd  (%r8,%rbx,8), %xmm6     /* x[j]                                  */
    vmulsd  (%r10,%rbx,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2     /* tmp += A[i][j] * x[j]                 */
    vmulsd  (%r11,%rbx,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4     /* y   += B[i][j] * x[j]                 */
    incq    %rbx
    jmp     .Ltail

    /* ---- stores and final scaling ---- */
.Lstore:
    vmovsd  %xmm2, (%rcx,%rax,8)    /* tmp[i] = row dot product              */
    vmulsd  %xmm2, %xmm0, %xmm8     /* alpha * tmp[i]                        */
    vmulsd  %xmm4, %xmm1, %xmm9     /* beta  * y[i]                          */
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  %xmm8, (%r9,%rax,8)     /* y[i] = alpha*tmp[i] + beta*y[i]       */

    leaq    (%r10,%rdi,8), %r10     /* advance to row i+1 of A               */
    leaq    (%r11,%rdi,8), %r11     /* advance to row i+1 of B               */
    incq    %rax
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
