/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * SysV AMD64:
 *   n     -> %rdi
 *   alpha -> %xmm0
 *   beta  -> %xmm1
 *   A     -> %rsi
 *   B     -> %rdx
 *   tmp   -> %rcx   (scratch, unused here)
 *   x     -> %r8
 *   y     -> %r9
 *
 * Requires AVX/AVX2 (no AVX-512, no FMA).
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm14          /* alpha */
    vmovapd %xmm1, %xmm15          /* beta  */

    movq    %rdi, %r11
    shlq    $3, %r11               /* row stride in bytes = n*8 */
    xorq    %r10, %r10             /* i = 0 */

    /* ---------------- row loop ---------------- */
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2    /* accA lo */
    vxorpd  %ymm3, %ymm3, %ymm3    /* accA hi */
    vxorpd  %ymm4, %ymm4, %ymm4    /* accB lo */
    vxorpd  %ymm5, %ymm5, %ymm5    /* accB hi */

    xorq    %rcx, %rcx             /* j = 0 */
    movq    %rdi, %rax
    andq    $-8, %rax              /* n & ~7 */
    jmp     .Lchk8

    /* 8 elements per iteration */
    .align  16
.Lloop8:
    vmovupd (%r8,%rcx,8), %ymm6
    vmovupd 32(%r8,%rcx,8), %ymm7

    vmulpd  (%rsi,%rcx,8), %ymm6, %ymm8
    vmulpd  32(%rsi,%rcx,8), %ymm7, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3

    vmulpd  (%rdx,%rcx,8), %ymm6, %ymm10
    vmulpd  32(%rdx,%rcx,8), %ymm7, %ymm11
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm11, %ymm5, %ymm5

    addq    $8, %rcx
.Lchk8:
    cmpq    %rax, %rcx
    jl      .Lloop8

    /* one optional block of 4 */
    movq    %rdi, %rax
    andq    $-4, %rax
    cmpq    %rax, %rcx
    jge     .Lreduce

    vmovupd (%r8,%rcx,8), %ymm6
    vmulpd  (%rsi,%rcx,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%rcx,8), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    addq    $4, %rcx

.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    /* horizontal sum of ymm2 -> xmm2[0] */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    /* horizontal sum of ymm4 -> xmm4[0] */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    /* scalar tail */
    jmp     .Lchk1
.Lloop1:
    vmovsd  (%r8,%rcx,8), %xmm6
    vmulsd  (%rsi,%rcx,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx,%rcx,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    addq    $1, %rcx
.Lchk1:
    cmpq    %rdi, %rcx
    jl      .Lloop1

    /* y[i] = alpha*sA + beta*sB */
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    addq    %r11, %rsi
    addq    %r11, %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
.Ldone:
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
