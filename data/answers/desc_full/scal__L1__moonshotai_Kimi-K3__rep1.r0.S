/* void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   n -> %rdi
 *   a -> %xmm0
 *   x -> %rsi
 *
 * Computes x[i] = a * x[i] for i in [0, n), in place.
 * Uses AVX (4 doubles per vector), unrolled 4x for the main loop.
 */
    .text
    .globl  scal
    .p2align 4
    .type   scal, @function
scal:
    /* broadcast a into all four lanes of %ymm1 (AVX-only sequence) */
    vmovddup    %xmm0, %xmm1            /* xmm1 = [a, a]          */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = [a, a, a, a]    */

    xorq        %rdx, %rdx              /* i = 0                  */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq        %rdi, %r8
    shrq        $4, %r8                 /* number of 16-blocks    */
    je          .Lblk4_setup
    .p2align 4
.Lblk16:
    vmovupd       (%rsi,%rdx,8), %ymm2
    vmovupd    32(%rsi,%rdx,8), %ymm3
    vmovupd    64(%rsi,%rdx,8), %ymm4
    vmovupd    96(%rsi,%rdx,8), %ymm5
    vmulpd      %ymm1, %ymm2, %ymm2
    vmulpd      %ymm1, %ymm3, %ymm3
    vmulpd      %ymm1, %ymm4, %ymm4
    vmulpd      %ymm1, %ymm5, %ymm5
    vmovupd     %ymm2,   (%rsi,%rdx,8)
    vmovupd     %ymm3, 32(%rsi,%rdx,8)
    vmovupd     %ymm4, 64(%rsi,%rdx,8)
    vmovupd     %ymm5, 96(%rsi,%rdx,8)
    addq        $16, %rdx
    decq        %r8
    jne         .Lblk16

.Lblk4_setup:
    andq        $15, %rdi               /* remaining elements (<16) */
    movq        %rdi, %r8
    shrq        $2, %r8                 /* number of 4-blocks       */
    je          .Ltail_setup
    .p2align 4
.Lblk4:
    vmovupd     (%rsi,%rdx,8), %ymm2
    vmulpd      %ymm1, %ymm2, %ymm2
    vmovupd     %ymm2, (%rsi,%rdx,8)
    addq        $4, %rdx
    decq        %r8
    jne         .Lblk4

.Ltail_setup:
    andq        $3, %rdi                /* scalar remainder (0..3)  */
    je          .Ldone
    .p2align 4
.Ltail:
    vmovsd      (%rsi,%rdx,8), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vmovsd      %xmm2, (%rsi,%rdx,8)
    incq        %rdx
    decq        %rdi
    jne         .Ltail

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
