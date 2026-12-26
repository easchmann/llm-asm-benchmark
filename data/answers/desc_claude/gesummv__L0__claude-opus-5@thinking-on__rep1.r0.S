/* gesummv: y = alpha*(A*x) + beta*(B*x)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = n
 *   xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * tmp is scratch only (final contents unchecked) so it is not written.
 * Uses AVX (no FMA, no AVX-512).
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm14           /* alpha */
    vmovapd %xmm1, %xmm15           /* beta  */

    movq    %rdi, %rax              /* row counter i = n ... 1 */
    movq    %rdi, %r11
    shlq    $3, %r11                /* r11 = n*8 = row stride in bytes */

/* ---------------------------------------------------------------- */
.Lrow:
    vxorpd  %ymm4, %ymm4, %ymm4     /* accA lo */
    vxorpd  %ymm5, %ymm5, %ymm5     /* accB lo */
    vxorpd  %ymm6, %ymm6, %ymm6     /* accA hi */
    vxorpd  %ymm7, %ymm7, %ymm7     /* accB hi */

    xorl    %ecx, %ecx              /* byte offset j*8 */

    movq    %r11, %rdi
    subq    $64, %rdi               /* limit for 8-wide blocks */
    js      .Ltail4                 /* n*8 < 64 */

    .p2align 4
.Lv8:
    vmovupd (%r8,%rcx), %ymm8
    vmovupd 32(%r8,%rcx), %ymm9
    vmulpd  (%rsi,%rcx), %ymm8, %ymm10
    vmulpd  32(%rsi,%rcx), %ymm9, %ymm11
    vmulpd  (%rdx,%rcx), %ymm8, %ymm12
    vmulpd  32(%rdx,%rcx), %ymm9, %ymm13
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm11, %ymm6, %ymm6
    vaddpd  %ymm12, %ymm5, %ymm5
    vaddpd  %ymm13, %ymm7, %ymm7
    addq    $64, %rcx
    cmpq    %rdi, %rcx
    jbe     .Lv8

.Ltail4:
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm5, %ymm5

    movq    %r11, %rdi
    subq    $32, %rdi
    js      .Lreduce                /* n*8 < 32 */
    cmpq    %rdi, %rcx
    ja      .Lreduce                /* fewer than 4 doubles left */

    /* at most one 4-wide block can remain */
    vmovupd (%r8,%rcx), %ymm8
    vmulpd  (%rsi,%rcx), %ymm8, %ymm10
    vmulpd  (%rdx,%rcx), %ymm8, %ymm12
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm12, %ymm5, %ymm5
    addq    $32, %rcx

.Lreduce:
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4

    vextractf128 $1, %ymm5, %xmm9
    vaddpd  %xmm9, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm9
    vaddsd  %xmm9, %xmm5, %xmm5

    .p2align 4
.Lscalar:
    cmpq    %r11, %rcx
    jae     .Lrowdone
    vmovsd  (%r8,%rcx), %xmm8
    vmulsd  (%rsi,%rcx), %xmm8, %xmm9
    vmulsd  (%rdx,%rcx), %xmm8, %xmm10
    vaddsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm10, %xmm5, %xmm5
    addq    $8, %rcx
    jmp     .Lscalar

.Lrowdone:
    vmulsd  %xmm14, %xmm4, %xmm4    /* alpha * tmp_i */
    vmulsd  %xmm15, %xmm5, %xmm5    /* beta  * y_i   */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    addq    $8, %r9
    addq    %r11, %rsi
    addq    %r11, %rdx
    decq    %rax
    jnz     .Lrow

    vzeroupper
.Ldone:
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
