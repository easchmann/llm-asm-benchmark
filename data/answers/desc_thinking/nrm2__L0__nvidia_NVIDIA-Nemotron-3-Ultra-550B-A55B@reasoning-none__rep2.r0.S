#include <stddef.h>

.text
.align 16
.global nrm2
.type nrm2, @function

/*
 * double nrm2(long n, const double *x)
 * Computes the Euclidean norm (L2 norm) of a double-precision vector.
 * Args:
 *   rdi = n (number of elements, >= 1)
 *   rsi = x (pointer to array of doubles)
 * Returns:
 *   xmm0 = sqrt(sum(x[i]^2))
 */
nrm2:
    /* ---- prologue (no stack frame needed) ---- */
    test    %rdi, %rdi              # if n == 0 (should not happen per spec, but safe)
    jle     .Lreturn_zero

    /* ---- clear accumulators ---- */
    vxorpd  %ymm0, %ymm0, %ymm0     # sum0 (AVX 256-bit)
    vxorpd  %ymm1, %ymm1, %ymm1     # sum1
    vxorpd  %ymm2, %ymm2, %ymm2     # sum2
    vxorpd  %ymm3, %ymm3, %ymm3     # sum3

    /* ---- vectorized loop: process 4 doubles per ymm, 4 ymm per iteration = 16 doubles ---- */
    mov     %rdi, %rcx              # rcx = n
    shr     $4, %rcx                # rcx = n / 16 (number of full 16-element chunks)
    jz      .Ltail                  # if n < 16, skip vector loop

    .align 16
.Lvec_loop:
    vmovupd (%rsi), %ymm4           # load x[i..i+3]
    vmovupd 32(%rsi), %ymm5         # load x[i+4..i+7]
    vmovupd 64(%rsi), %ymm6         # load x[i+8..i+11]
    vmovupd 96(%rsi), %ymm7         # load x[i+12..i+15]

    vmulpd  %ymm4, %ymm4, %ymm4     # square
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0     # accumulate
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi              # advance pointer by 16 doubles = 128 bytes
    dec     %rcx
    jnz     .Lvec_loop

    /* ---- horizontal reduction of the four ymm accumulators ---- */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* reduce ymm0 (4 doubles) to a single double in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add within low 128
    vhaddpd %xmm0, %xmm0, %xmm0     # now xmm0[0] holds the vector sum

.Ltail:
    /* ---- scalar cleanup for remaining elements (n % 16) ---- */
    and     $15, %rdi               # rdi = n % 16
    jz      .Lsqrt                  # no remainder

    /* use xmm1 as scalar accumulator (already zeroed from vxorpd %ymm1) */
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_loop:
    vmovsd  (%rsi), %xmm2           # load x[i]
    vmulsd  %xmm2, %xmm2, %xmm2     # square
    vaddsd  %xmm2, %xmm1, %xmm1     # accumulate
    add     $8, %rsi
    dec     %rdi
    jnz     .Lscalar_loop

    vaddsd  %xmm1, %xmm0, %xmm0     # add scalar remainder to vector sum

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt(sum)
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0     # return 0.0
    ret

.size nrm2, .-nrm2
