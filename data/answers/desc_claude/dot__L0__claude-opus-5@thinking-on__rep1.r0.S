/* dot product: double dot(long n, const double *x, const double *y)
 * SysV AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0
 * AVX (256-bit), no FMA, no AVX-512.
 */
    .text
    .globl  dot
    .type   dot, @function
dot:
    /* four 256-bit accumulators = 0.0 (vxorpd on xmm also clears upper lane) */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xorl    %eax, %eax              /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
.L16:
    leaq    16(%rax), %r8
    cmpq    %rdi, %r8
    jg      .L16_done

    vmovupd   (%rsi,%rax,8), %ymm4
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm5
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi,%rax,8), %ymm6
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3

    movq    %r8, %rax
    jmp     .L16

.L16_done:
    /* combine the four accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* ---- 4 doubles per iteration ---- */
.L4:
    leaq    4(%rax), %r8
    cmpq    %rdi, %r8
    jg      .L4_done

    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    movq    %r8, %rax
    jmp     .L4

.L4_done:
    /* horizontal sum of ymm0 -> xmm0 scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* ---- scalar remainder ---- */
.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
