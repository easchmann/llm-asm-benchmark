/* double dot(long n, const double *x, const double *y) */
.section .text
.global dot
.type dot, @function
dot:
    /* RDI = n, RSI = x, RDX = y */
    /* Save n in RCX for remainder calculation */
    mov     %rdi, %rcx

    /* Zero four YMM accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Vector loop counter = n / 16 */
    shr     $4, %rcx              /* divide by 16 */
    jz      .Lremainder           /* if n < 16, skip vector loop */

.Lvector_loop:
    /* Load 4 vectors (16 doubles) from x */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    /* Load 4 vectors from y */
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    /* Multiply and accumulate */
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    /* Advance pointers by 16 doubles = 128 bytes */
    add     $128, %rsi
    add     $128, %rdx

    dec     %rcx
    jnz     .Lvector_loop

    /* Combine the four YMM accumulators into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* Horizontal sum of ymm0 (4 doubles) -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    /* sum of two doubles in xmm0 */

.Lremainder:
    /* Remainder count = n % 16 */
    mov     %rdi, %rcx
    and     $15, %rcx
    jz      .Ldone

    /* RSI and RDX now point to the first unprocessed element */
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    /* Result is in xmm0 */
    ret

.size dot, .-dot
