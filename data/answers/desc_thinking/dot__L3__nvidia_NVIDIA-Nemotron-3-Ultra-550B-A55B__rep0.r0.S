#include <immintrin.h>

/* double dot(long n, const double *x, const double *y) */
.text
.global dot
.type dot, @function
dot:
    /* RDI = n, RSI = x, RDX = y */
    /* Save original n in R8 */
    mov     r8, rdi

    /* Zero four YMM accumulators */
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    /* Vector loop counter = n / 16 */
    mov     rcx, rdi
    shr     rcx, 4              /* divide by 16 */
    jz      .Lremainder         /* if n < 16, skip vector loop */

.Lvector_loop:
    /* Load 4 vectors (16 doubles) from x */
    vmovupd ymm4,  [rsi]
    vmovupd ymm5,  [rsi + 32]
    vmovupd ymm6,  [rsi + 64]
    vmovupd ymm7,  [rsi + 96]

    /* Load 4 vectors from y */
    vmovupd ymm8,  [rdx]
    vmovupd ymm9,  [rdx + 32]
    vmovupd ymm10, [rdx + 64]
    vmovupd ymm11, [rdx + 96]

    /* Multiply and accumulate */
    vmulpd  ymm4, ymm4, ymm8
    vmulpd  ymm5, ymm5, ymm9
    vmulpd  ymm6, ymm6, ymm10
    vmulpd  ymm7, ymm7, ymm11

    vaddpd  ymm0, ymm0, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm2, ymm2, ymm6
    vaddpd  ymm3, ymm3, ymm7

    /* Advance pointers by 16 doubles = 128 bytes */
    add     rsi, 128
    add     rdx, 128

    dec     rcx
    jnz     .Lvector_loop

    /* Combine the four YMM accumulators into ymm0 */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2

    /* Horizontal sum of ymm0 (4 doubles) -> xmm0 */
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0    /* sum of two doubles in xmm0 */

.Lremainder:
    /* Remainder count = n % 16 */
    mov     rcx, r8
    and     rcx, 15
    jz      .Ldone

    /* RSI and RDX now point to the first unprocessed element */
.Lscalar_loop:
    vmovsd  xmm1, [rsi]
    vmulsd  xmm1, xmm1, [rdx]
    vaddsd  xmm0, xmm0, xmm1

    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Lscalar_loop

.Ldone:
    /* Result is in xmm0 */
    ret

.size dot, .-dot
