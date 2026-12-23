/* File: dot.S
 * double dot(long n, const double *x, const double *y)
 * Computes sum over i of x[i]*y[i].
 * GNU assembler, AT&T syntax, x86-64 System V, Linux.
 * Uses AVX (no AVX-512).
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* rdi = n, rsi = x, rdx = y */

    /* vector accumulators */
    vxorps      %ymm0, %ymm0, %ymm0     /* acc0 */
    vxorps      %ymm1, %ymm1, %ymm1     /* acc1 */
    vxorps      %ymm2, %ymm2, %ymm2     /* acc2 */
    vxorps      %ymm3, %ymm3, %ymm3     /* acc3 */
    /* scalar accumulator for remainder */
    vxorps      %xmm5, %xmm5, %xmm5

    /* number of full 16-element (4 x 4-double vector) groups */
    mov         %rdi, %rax
    shr         $4, %rax
    jz          .Lscalar_prepare

    mov         %rax, %rcx

.Lvloop:
    vmovupd     (%rsi), %ymm4
    vmulpd      (%rdx), %ymm4, %ymm4
    vaddpd      %ymm4, %ymm0, %ymm0

    vmovupd     32(%rsi), %ymm4
    vmulpd      32(%rdx), %ymm4, %ymm4
    vaddpd      %ymm4, %ymm1, %ymm1

    vmovupd     64(%rsi), %ymm4
    vmulpd      64(%rdx), %ymm4, %ymm4
    vaddpd      %ymm4, %ymm2, %ymm2

    vmovupd     96(%rsi), %ymm4
    vmulpd      96(%rdx), %ymm4, %ymm4
    vaddpd      %ymm4, %ymm3, %ymm3

    add         $128, %rsi
    add         $128, %rdx
    sub         $1, %rcx
    jnz         .Lvloop

.Lscalar_prepare:
    /* remaining elements: n & 15 */
    mov         %rdi, %rcx
    and         $15, %rcx
    jz          .Lhsum

.Lsloop:
    movsd       (%rsi), %xmm4
    mulsd       (%rdx), %xmm4
    addsd       %xmm4, %xmm5
    add         $8, %rsi
    add         $8, %rdx
    sub         $1, %rcx
    jnz         .Lsloop

.Lhsum:
    /* combine the four vector accumulators */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

    /* horizontal sum of the 4 doubles in ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0     /* [a0+a1, a2+a3] */
    vhaddpd     %xmm0, %xmm0, %xmm0     /* low = a0+a1+a2+a3 */

    /* add scalar remainder */
    vaddsd      %xmm5, %xmm0, %xmm0

    vzeroupper
    ret

    .size   dot, .-dot
