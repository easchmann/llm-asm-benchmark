/* void axpy(long n, double a, const double *x, double *y)
 * y[i] = a * x[i] + y[i]
 *
 * System V AMD64 ABI:
 *   n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
 *
 * Uses AVX (VEX-encoded) vmulpd/vaddpd, separate multiply and add
 * (no FMA), so rounding matches a plain scalar a*x[i] + y[i].
 * Unaligned loads/stores are used. Main loop handles 8 doubles per
 * iteration, then a 4-wide step, then a scalar tail.
 */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

    vbroadcastsd %xmm0, %ymm0       /* ymm0 = {a, a, a, a}; low lane of xmm0 still = a */

    movq    %rdi, %r8
    andq    $-8, %r8                /* r8 = n rounded down to a multiple of 8 */
    xorl    %ecx, %ecx              /* i = 0 */

.Lloop8:
    cmpq    %r8, %rcx
    jae     .Lrem4

    vmovupd     (%rsi,%rcx,8), %ymm1
    vmovupd     32(%rsi,%rcx,8), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1      /* a * x[i..i+3]     */
    vmulpd      %ymm0, %ymm2, %ymm2      /* a * x[i+4..i+7]   */
    vaddpd      (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd      32(%rdx,%rcx,8), %ymm2, %ymm2
    vmovupd     %ymm1, (%rdx,%rcx,8)
    vmovupd     %ymm2, 32(%rdx,%rcx,8)

    addq    $8, %rcx
    jmp     .Lloop8

.Lrem4:
    movq    %rdi, %r8
    subq    %rcx, %r8               /* r8 = remaining elements (0..7) */
    cmpq    $4, %r8
    jb      .Ltail

    vmovupd     (%rsi,%rcx,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vaddsd      (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper                      /* avoid AVX/SSE transition penalties */
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
