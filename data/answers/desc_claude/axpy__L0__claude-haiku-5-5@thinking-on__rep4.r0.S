/* void axpy(long n, double a, const double *x, double *y)
 *
 * y[i] = a * x[i] + y[i] for 0 <= i < n
 *
 * System V AMD64 ABI:
 *   %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 * Uses AVX/AVX2 (VEX-encoded), no AVX-512, no FMA, no calls.
 * Separate multiply and add are used so results match the
 * C expression a*x[i] + y[i] exactly (no contraction).
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1        # ymm1 = {a, a, a, a}

    mov     %rdi, %r8
    and     $-8, %r8                 # r8 = n rounded down to a multiple of 8

    xor     %ecx, %ecx               # i = 0
    cmp     %r8, %rcx
    jae     .Ltail

.Lloop8:
    vmulpd    (%rsi,%rcx,8), %ymm1, %ymm2        # ymm2 = a * x[i..i+3]
    vmulpd  32(%rsi,%rcx,8), %ymm1, %ymm3        # ymm3 = a * x[i+4..i+7]
    vaddpd    (%rdx,%rcx,8), %ymm2, %ymm2        # ymm2 += y[i..i+3]
    vaddpd  32(%rdx,%rcx,8), %ymm3, %ymm3        # ymm3 += y[i+4..i+7]
    vmovupd %ymm2,    (%rdx,%rcx,8)
    vmovupd %ymm3,  32(%rdx,%rcx,8)
    add     $8, %rcx
    cmp     %r8, %rcx
    jb      .Lloop8

.Ltail:
    cmp     %rdi, %rcx
    jae     .Ldone

.Lscalar:
    vmulsd    (%rsi,%rcx,8), %xmm0, %xmm2        # xmm2 = a * x[i]
    vaddsd    (%rdx,%rcx,8), %xmm2, %xmm2        # xmm2 += y[i]
    vmovsd  %xmm2, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lscalar

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
