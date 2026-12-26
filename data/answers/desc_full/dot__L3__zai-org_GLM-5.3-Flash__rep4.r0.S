/* double dot(long n, const double *x, const double *y) */
/* System V AMD64: n in %rdi, x in %rsi, y in %rdx, result returned in %xmm0 */

    .text
    .globl dot
    .type  dot, @function

dot:
    /* Zero accumulators:
       %ymm1 : vector accumulator (4 doubles at a time)
       %xmm0 : scalar accumulator for remainder elements */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %xmm0, %xmm0, %xmm0

    /* r8 = number of full 8-element chunks (two ymm vectors each) */
    mov     %rdi, %r8
    shr     $3, %r8
    test    %r8, %r8
    jz      .Ltail4

.Lloop8:
    vmovupd  (%rsi),  %ymm2
    vmovupd  (%rdx),  %ymm3
    vmulpd   %ymm2, %ymm3, %ymm2

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd   %ymm4, %ymm5, %ymm4

    vaddpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm4, %ymm1, %ymm1

    add     $64, %rsi
    add     $64, %rdx
    dec     %r8
    jne     .Lloop8

.Ltail4:
    /* one leftover 4-element vector? (bit 2 of n) */
    mov     %rdi, %r8
    and     $4, %r8d
    jz      .Lscalar

    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    add     $32, %rsi
    add     $32, %rdx

.Lscalar:
    /* remaining 0..3 elements, one double at a time */
    and     $3, %edi
    jz      .Ldone

.Lsloop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %edi
    jne     .Lsloop

.Ldone:
    /* Horizontal sum of %ymm1 and add scalar tail %xmm0 */
    vextractf128 $1, %ymm1, %xmm2   /* high 128-bit lane */
    vaddpd  %xmm2, %xmm1, %xmm1     /* sum the two lanes */
    vunpckhpd %xmm1, %xmm1, %xmm2   /* high double of the 128-bit sum */
    vaddsd  %xmm2, %xmm1, %xmm1     /* low + high */
    vaddsd  %xmm1, %xmm0, %xmm0     /* add scalar remainder */

    vzeroupper
    ret

    .size dot, .-dot
