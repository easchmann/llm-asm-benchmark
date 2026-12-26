/*
 * void scal(long n, double a, double *x);
 *
 * x = a * x, element-wise, computed in place.  n >= 1.
 *
 * System V AMD64 calling convention:  n -> rdi,  a -> xmm0,  x -> rdx.
 * Uses only VEX (AVX/AVX2) instructions; no AVX-512, no external calls.
 */
    .text
    .globl  scal
    .type   scal, @function
    .p2align 4
scal:
    /* ymm0 = {a, a, a, a}; the low 64-bit lane of xmm0 still holds a,
       which is reused by the scalar tail loop. */
    vbroadcastsd %xmm0, %ymm0

    movq  %rdi, %r8
    shrq  $4,  %r8                 /* r8 = n / 16 : full 4x-ymm blocks   */
    movq  %rdi, %r9
    andq  $15, %r9                 /* r9 = n % 16 : remaining elements   */

    testq %r8, %r8
    je    .Ltail

    /* Main loop: 16 doubles (4 x 256-bit vectors) per iteration. */
    .p2align 4
.Lmain:
    vmulpd     0(%rdx), %ymm0, %ymm1
    vmulpd    32(%rdx), %ymm0, %ymm2
    vmulpd    64(%rdx), %ymm0, %ymm3
    vmulpd    96(%rdx), %ymm0, %ymm4
    vmovupd    %ymm1,  0(%rdx)
    vmovupd    %ymm2, 32(%rdx)
    vmovupd    %ymm3, 64(%rdx)
    vmovupd    %ymm4, 96(%rdx)
    addq  $128, %rdx
    decq  %r8
    jne   .Lmain

    /* Tail: handle the remaining < 16 elements one at a time. */
.Ltail:
    testq %r9, %r9
    je    .Ldone
.Ltail_loop:
    vmulsd (%rdx), %xmm0, %xmm1
    vmovsd %xmm1, (%rdx)
    addq  $8, %rdx
    decq  %r9
    jne   .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack, "", @progbits
