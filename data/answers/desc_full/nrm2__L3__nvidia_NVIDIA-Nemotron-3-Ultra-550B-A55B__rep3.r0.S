/*
 * double nrm2(long n, const double *x)
 * Compute the Euclidean norm (2-norm) of a vector of doubles.
 * Uses AVX2 (256-bit) vectorization with 4 accumulators.
 */
#include <sys/asm.h>

.text
.global nrm2
.type nrm2, @function
nrm2:
    /* Arguments: rdi = n, rsi = x */
    mov %rdi, %rcx            /* rcx = n */
    mov %rsi, %rdx            /* rdx = x pointer */

    /* Zero four YMM accumulators */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    /* Main vector loop: process 16 elements (4 YMM loads) per iteration */
.Lvector_loop:
    cmp $16, %rcx
    jl .Lvector_done

    /* Load 4 consecutive YMM vectors (4 doubles each = 16 doubles) */
    vmovupd (%rdx), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmovupd 64(%rdx), %ymm6
    vmovupd 96(%rdx), %ymm7

    /* Square each element */
    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7

    /* Accumulate into separate registers for ILP */
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm7, %ymm3, %ymm3

    add $128, %rdx            /* advance pointer by 16 doubles (128 bytes) */
    sub $16, %rcx
    jmp .Lvector_loop

.Lvector_done:
    /* Combine the four accumulators into ymm0 */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    /* Horizontal sum of the 4 doubles in ymm0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits -> xmm1 */
    vaddpd %xmm1, %xmm0, %xmm0      /* add low and high halves */
    vhaddpd %xmm0, %xmm0, %xmm0     /* hadd adjacent pairs */
    vhaddpd %xmm0, %xmm0, %xmm0     /* hadd again -> sum in low 64 bits of xmm0 */

    /* Process remaining 0-15 elements with scalar code */
    test %rcx, %rcx
    jz .Lsqrt

.Lscalar_loop:
    movsd (%rdx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_loop

.Lsqrt:
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
