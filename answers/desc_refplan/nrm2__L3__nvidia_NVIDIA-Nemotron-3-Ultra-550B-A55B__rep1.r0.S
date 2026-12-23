/* nrm2.S - Compute the Euclidean norm (L2 norm) of a double-precision vector.
 *
 * double nrm2(long n, const double *x)
 *
 * System V AMD64 ABI:
 *   n  in %rdi
 *   x  in %rsi
 *   returns double in %xmm0
 *
 * Uses AVX (256-bit) for the vectorized part, scalar fallback for the remainder.
 * No external calls, no stack frame needed.
 */

#include <asm/asm.h>

.section .text
.balign 16
.globl nrm2
.type nrm2, @function

nrm2:
    /* ------------------------------------------------------------
     * Register usage:
     *   %rdi  = n (input, preserved for scalar loop)
     *   %rsi  = x (input, base pointer)
     *   %rcx  = element index i
     *   %rax  = n & -4  (vector loop limit)
     *   %ymm0 = vector accumulator (sum of squares)
     *   %ymm1 = temporary vector load
     *   %xmm0 = scalar accumulator / final result
     * ------------------------------------------------------------ */

    /* Compute vector loop limit: rax = n & -4 */
    mov     %rdi, %rax
    and     $-4, %rax              # rax = n & ~3

    /* Clear vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0

    /* Vector loop: process 4 doubles per iteration */
    xor     %rcx, %rcx             # i = 0
.Lvec_loop:
    cmp     %rax, %rcx
    jae     .Lvec_done

    /* Load 4 doubles (unaligned) */
    vmovupd (%rsi,%rcx,8), %ymm1   # ymm1 = x[i..i+3]

    /* Square each element */
    vmulpd  %ymm1, %ymm1, %ymm1    # ymm1 = ymm1 * ymm1

    /* Accumulate */
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 += ymm1

    add     $4, %rcx               # i += 4
    jmp     .Lvec_loop

.Lvec_done:
    /* ------------------------------------------------------------
     * Reduce the 4 lanes of ymm0 to a single double in xmm0.
     * 1. Add upper 128 bits to lower 128 bits.
     * 2. Horizontal add the two remaining lanes.
     * ------------------------------------------------------------ */
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = ymm0[127:64] (upper 128 bits)
    vaddpd       %xmm1, %xmm0, %xmm0# xmm0 = lower + upper
    vhaddpd      %xmm0, %xmm0, %xmm0# xmm0 = [sum0+sum1, sum0+sum1]
    /* Now the low 64 bits of xmm0 hold the total sum from vector part */

    /* ------------------------------------------------------------
     * Scalar loop: handle remaining elements (n % 4).
     * rcx already equals the vector loop limit (multiple of 4).
     * ------------------------------------------------------------ */
.Lscalar_loop:
    cmp     %rdi, %rcx
    jae     .Lscalar_done

    /* Load scalar double, square, accumulate */
    vmovsd  (%rsi,%rcx,8), %xmm1   # xmm1 = x[i]
    vmulsd  %xmm1, %xmm1, %xmm1    # xmm1 = x[i]^2
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 += x[i]^2

    inc     %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    /* Square root of the accumulated sum */
    vsqrtsd %xmm0, %xmm0, %xmm0    # xmm0 = sqrt(xmm0)

    /* Clean up upper YMM state before returning */
    vzeroupper

    ret

.size nrm2, .-nrm2
