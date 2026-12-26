/* void axpy(long n, double a, const double *x, double *y);
 *
 * Computes y[i] += a * x[i] for 0 <= i < n, in place.
 *
 * Arguments (System V AMD64):
 *   %rdi = n
 *   %xmm0 = a
 *   %rsi = x
 *   %rdx = y
 *
 * Uses AVX/AVX2 (VEX-encoded) with a 4-wide vector loop and a scalar tail.
 * Separate vmulpd and vaddpd are used (no FMA), so the rounding matches
 * the plain C expression y[i] + a * x[i].
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    vbroadcastsd %xmm0, %ymm0          /* ymm0 = {a, a, a, a} */

    mov   %rdi, %rax
    and   $-4, %rax                    /* rax = n rounded down to a multiple of 4 */
    xor   %ecx, %ecx                   /* i = 0 */

.Lvec_loop:
    cmp   %rax, %rcx
    jae   .Ltail_start
    vmovupd (%rsi,%rcx,8), %ymm1       /* ymm1 = x[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1        /* ymm1 = a * x[i..i+3] */
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* ymm1 += y[i..i+3] */
    vmovupd %ymm1, (%rdx,%rcx,8)       /* y[i..i+3] = ymm1 */
    add   $4, %rcx
    jmp   .Lvec_loop

.Ltail_start:
    /* %rcx == n & ~3; process remaining 0..3 elements one at a time */
.Ltail_loop:
    cmp   %rdi, %rcx
    jae   .Ldone
    vmovsd (%rsi,%rcx,8), %xmm1        /* xmm1 = x[i] */
    vmulsd %xmm0, %xmm1, %xmm1         /* xmm1 = a * x[i] */
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1 /* xmm1 += y[i] */
    vmovsd %xmm1, (%rdx,%rcx,8)        /* y[i] = xmm1 */
    inc   %rcx
    jmp   .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
