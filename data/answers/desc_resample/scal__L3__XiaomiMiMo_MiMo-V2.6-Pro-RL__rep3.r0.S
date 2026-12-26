/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n in %rdi, a in %xmm0, x in %rsi
 *
 * x[i] *= a  for i = 0 .. n-1, in place.
 *
 * Uses SSE2 / AVX / AVX2 only (no AVX-512, no calls, no assumptions on n).
 */

        .text
        .globl  scal
        .type   scal, @function
        .align  16
scal:
        /* Broadcast a into all four lanes of %ymm0 (lane 0 == %xmm0). */
        vbroadcastsd    %xmm0, %ymm0

        /* --- scalar prefix: handle (n % 4) elements first -------------- */
        movq    %rdi, %rcx
        andq    $3, %rcx                /* rcx = n % 4                    */
        jz      .Lskip_scalar

.Lscalar:
        vmulsd  (%rsi), %xmm0, %xmm1    /* scalar lane of the broadcast   */
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lscalar

.Lskip_scalar:
        /* --- vector part: (n / 4) * 4 elements remain ------------------ */
        movq    %rdi, %rcx
        andq    $-4, %rcx               /* rcx = n & ~3  (multiple of 4)  */
        jz      .Ldone

        cmpq    $8, %rcx
        jb      .Lsimd4

        /* 8 doubles per iteration (two 256-bit vectors) */
.Lsimd8:
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rcx                /* rcx stays a multiple of 4      */
        cmpq    $8, %rcx
        jae     .Lsimd8

        /* rcx is now 0 or 4 */
.Lsimd4:
        testq   %rcx, %rcx
        je      .Ldone
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
