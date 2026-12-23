/*  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B,
 *               double *tmp, const double *x, double *y)
 *
 *  System V AMD64 ABI:   rdi = n
 *                        xmm0 = alpha, xmm1 = beta
 *                        rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 *  y[i] = alpha * (A row i . x) + beta * (B row i . x)
 *
 *  Each row is processed as a vectorised dot product (AVX, 256 bit):
 *  8 elements per iteration (two independent accumulators per matrix),
 *  a 4-wide step for the remainder, and scalar steps for the last 0..3
 *  elements.  The results are reduced and combined at the end of the row.
 *  `tmp` is not needed, it is completely ignored.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    pushq   %rbx
    pushq   %r12
    subq    $16, %rsp

    vmovsd  %xmm0, (%rsp)           /* save alpha */
    vmovsd  %xmm1, 8(%rsp)          /* save beta  */

    movq    %rdi, %rbx              /* rbx = n (constant)          */
    movq    %rdi, %r12              /* r12 = rows still to do      */
    movq    %rsi, %r10              /* r10 = cursor into A         */
    movq    %rdx, %r11              /* r11 = cursor into B         */

    .p2align 4
.Lrow:
    movq    %r8,  %rax              /* rax = cursor into x         */
    movq    %rbx, %rcx              /* rcx = elements left in row  */

    vxorpd  %ymm0, %ymm0, %ymm0     /* sumA, lanes 0..3 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* sumA, lanes 4..7 */
    vxorpd  %ymm2, %ymm2, %ymm2     /* sumB, lanes 0..3 */
    vxorpd  %ymm3, %ymm3, %ymm3     /* sumB, lanes 4..7 */
    vxorpd  %xmm10, %xmm10, %xmm10  /* sumA scalar tail */
    vxorpd  %xmm11, %xmm11, %xmm11  /* sumB scalar tail */

    cmpq    $8, %rcx
    jb      .Ltail4

    .p2align 4
.Lloop8:
    vmovupd (%rax), %ymm4           /* x[j..j+3]      */
    vmovupd 32(%rax), %ymm5         /* x[j+4..j+7]    */

    vmovupd (%r10), %ymm6           /* A[i][j..j+3]   */
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd 32(%r10), %ymm7         /* A[i][j+4..j+7] */
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1

    vmovupd (%r11), %ymm8           /* B[i][j..j+3]   */
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2

    vmovupd 32(%r11), %ymm9         /* B[i][j+4..j+7] */
    vmulpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3

    addq    $64, %rax
    addq    $64, %r10
    addq    $64, %r11
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     .Lloop8

    .p2align 4
.Ltail4:
    cmpq    $4, %rcx
    jb      .Ltail1

    vmovupd (%rax), %ymm4           /* x[j..j+3] */
    vmovupd (%r10), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmovupd (%r11), %ymm8
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rcx
.Ltail1:
    testq   %rcx, %rcx
    je      .Lreduce

    .p2align 4
.Lloop1:
    vmovsd  (%rax), %xmm4
    vmovsd  (%r10), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm10, %xmm10
    vmovsd  (%r11), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm11, %xmm11

    addq    $8, %rax
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jne     .Lloop1

    .p2align 4
.Lreduce:
    /* sumA = ymm0 + ymm1 + tail */
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0     /* [a0+a2, a1+a3]   */
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    vaddsd      %xmm10, %xmm0, %xmm0    /* sumA in xmm0     */

    /* sumB = ymm2 + ymm3 + tail */
    vaddpd      %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd      %xmm3, %xmm2, %xmm2
    vunpckhpd   %xmm2, %xmm2, %xmm3
    vaddsd      %xmm3, %xmm2, %xmm2
    vaddsd      %xmm11, %xmm2, %xmm2    /* sumB in xmm2     */

    /* y[i] = alpha * sumA + beta * sumB */
    vmovsd      (%rsp), %xmm6           /* alpha */
    vmulsd      %xmm0, %xmm6, %xmm6
    vmovsd      8(%rsp), %xmm7          /* beta  */
    vmulsd      %xmm2, %xmm7, %xmm7
    vaddsd      %xmm7, %xmm6, %xmm6

    vmovsd      %xmm6, (%r9)
    addq        $8, %r9

    decq        %r12
    jne         .Lrow

    vzeroupper
    addq    $16, %rsp
    popq    %r12
    popq    %rbx
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
