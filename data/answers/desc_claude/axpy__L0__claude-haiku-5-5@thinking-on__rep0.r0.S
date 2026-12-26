/* void axpy(long n, double a, const double *x, double *y)
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * y[i] = a * x[i] + y[i]
 *
 * Uses separate vmulpd and vaddpd rather than FMA, so each element is
 * rounded exactly as in the C expression a*x[i] + y[i].
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0          # ymm0 = {a, a, a, a}  (AVX2)

    xorq    %rax, %rax                 # i = 0
    movq    %rdi, %r9
    andq    $-8, %r9                   # r9 = n rounded down to a multiple of 8

    # Main loop: 8 doubles per iteration (two ymm vectors)
.Lloop8:
    cmpq    %r9, %rax
    jae     .Lrem4

    vmovupd      (%rsi,%rax,8), %ymm1
    vmovupd    32(%rsi,%rax,8), %ymm2
    vmulpd       %ymm0, %ymm1, %ymm1
    vmulpd       %ymm0, %ymm2, %ymm2
    vaddpd       (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd     32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd      %ymm1,   (%rdx,%rax,8)
    vmovupd      %ymm2, 32(%rdx,%rax,8)

    addq    $8, %rax
    jmp     .Lloop8

    # At most one remaining 4-element vector
.Lrem4:
    leaq    4(%rax), %r10
    cmpq    %rdi, %r10
    ja      .Lscalar

    vmovupd      (%rsi,%rax,8), %ymm1
    vmulpd       %ymm0, %ymm1, %ymm1
    vaddpd       (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd      %ymm1, (%rdx,%rax,8)
    addq    $4, %rax

    # At most three remaining scalar elements
.Lscalar:
    cmpq    %rdi, %rax
    jae     .Lout

    vmovsd       (%rsi,%rax,8), %xmm1
    vmulsd       %xmm0, %xmm1, %xmm1
    vaddsd       (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd       %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lscalar

.Lout:
    vzeroupper                         # avoid AVX/SSE transition penalties
.Ldone:
    ret

    .size  axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
