/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * SysV AMD64 argument mapping:
 *   n      -> %rdi
 *   alpha  -> %xmm0
 *   beta   -> %xmm1
 *   A      -> %rsi
 *   B      -> %rdx
 *   tmp    -> %rcx   (unused: scratch, final contents not checked)
 *   x      -> %r8
 *   y      -> %r9
 *
 * Strategy: for each row i compute two dot products in one pass over x
 * (one against row i of A, one against row i of B), using 4 independent
 * 256-bit accumulators (8 doubles per inner iteration), then
 * y[i] = alpha*dotA + beta*dotB.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
    .align  16
gesummv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rbx              /* n                         */
    movq    %rsi, %r11              /* A row pointer             */
    movq    %rdx, %r12              /* B row pointer             */
    leaq    0(,%rdi,8), %r13        /* row stride in bytes = 8*n */
    xorq    %r10, %r10              /* i = 0                     */

    movq    %rbx, %r14
    andq    $-8, %r14               /* n8 = n & ~7               */
    movq    %rbx, %r15
    andq    $-4, %r15               /* n4 = n & ~3               */

    .align  16
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     /* accA0 */
    vxorpd  %ymm3, %ymm3, %ymm3     /* accA1 */
    vxorpd  %ymm4, %ymm4, %ymm4     /* accB0 */
    vxorpd  %ymm5, %ymm5, %ymm5     /* accB1 */
    xorq    %rax, %rax              /* j = 0 */

    testq   %r14, %r14
    jz      .Lafter8

    .align  16
.Lvec8:
    vmovupd (%r8,%rax,8),   %ymm6
    vmovupd 32(%r8,%rax,8), %ymm7

    vmovupd (%r11,%rax,8),   %ymm8
    vmovupd 32(%r11,%rax,8), %ymm9
    vmulpd  %ymm6, %ymm8, %ymm8
    vmulpd  %ymm7, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3

    vmovupd (%r12,%rax,8),   %ymm10
    vmovupd 32(%r12,%rax,8), %ymm11
    vmulpd  %ymm6, %ymm10, %ymm10
    vmulpd  %ymm7, %ymm11, %ymm11
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm11, %ymm5, %ymm5

    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Lvec8

.Lafter8:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    /* at most one 4-wide block remains before the scalar tail */
    cmpq    %r15, %rax
    jae     .Lafter4

    vmovupd (%r8,%rax,8),  %ymm6
    vmovupd (%r11,%rax,8), %ymm8
    vmovupd (%r12,%rax,8), %ymm10
    vmulpd  %ymm6, %ymm8, %ymm8
    vmulpd  %ymm6, %ymm10, %ymm10
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm10, %ymm4, %ymm4
    addq    $4, %rax

.Lafter4:
    /* horizontal reduction of the A accumulator */
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    /* horizontal reduction of the B accumulator */
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4

    /* scalar tail: j = n4 .. n-1 */
    cmpq    %rbx, %rax
    jae     .Lrowend

    .align  16
.Lscalar:
    vmovsd  (%r8,%rax,8),  %xmm6
    vmovsd  (%r11,%rax,8), %xmm8
    vmovsd  (%r12,%rax,8), %xmm10
    vmulsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm10, %xmm4, %xmm4
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lscalar

.Lrowend:
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * (A x)_i */
    vmulsd  %xmm1, %xmm4, %xmm4     /* beta  * (B x)_i */
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    addq    %r13, %r11
    addq    %r13, %r12
    incq    %r10
    cmpq    %rbx, %r10
    jb      .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
