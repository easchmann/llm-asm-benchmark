/*
 * dot product: double dot(long n, const double *x, const double *y)
 * System V AMD64 ABI: n in RDI, x in RSI, y in RDX, return in XMM0
 * Uses AVX2 (YMM registers, 4 doubles per vector).
 */
.section .text
.global dot
.type dot, @function
dot:
    /* Save n in RCX for later remainder handling */
    mov     %rdi, %rcx

    /* Zero four YMM accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Main loop: process 16 doubles (4 YMM) per iteration */
    shr     $4, %rcx                /* rcx = n / 16 */
    jz      2f                      /* jump to remainder handling if zero */

1:  /* Load 4 YMM vectors from x */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    /* Fused multiply-add into accumulators */
    vfmadd231pd (%rdx), %ymm4, %ymm0
    vfmadd231pd 32(%rdx), %ymm5, %ymm1
    vfmadd231pd 64(%rdx), %ymm6, %ymm2
    vfmadd231pd 96(%rdx), %ymm7, %ymm3

    add     $128, %rsi              /* 16 doubles * 8 bytes = 128 */
    add     $128, %rdx
    dec     %rcx
    jnz     1b

2:  /* Remainder: handle (n % 16) doubles in chunks of 4 */
    mov     %rdi, %rcx
    and     $15, %rcx               /* rcx = n % 16 */
    shr     $2, %rcx                /* rcx = (n % 16) / 4 */
    jz      4f

3:  vmovupd (%rsi), %ymm4
    vfmadd231pd (%rdx), %ymm4, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     3b

4:  /* Final 1-3 doubles: scalar cleanup */
    mov     %rdi, %rcx
    and     $3, %rcx                /* rcx = n % 4 */
    jz      6f

5:  vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     /* accumulate into low 64 bits of ymm0 */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     5b

6:  /* Horizontal sum of the four YMM accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     /* ymm0 now holds 4 partial sums */

    /* Reduce ymm0 to a single double in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* result in low 64 bits of xmm0 */

    ret
.size dot, .-dot
