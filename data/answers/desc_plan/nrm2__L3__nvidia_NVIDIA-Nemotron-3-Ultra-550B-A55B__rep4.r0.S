/* nrm2.S - Euclidean norm of a double vector (AVX) */
/* double nrm2(long n, const double *x) */

#include <sys/asm.h>

.section .text
.balign 32
.globl nrm2
.type nrm2,@function

nrm2:
    /* rdi = n, rsi = x */
    /* Zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    xorpd   %xmm5, %xmm5

    /* rcx = n / 16 */
    mov     %rdi, %rcx
    shr     $4, %rcx
    test    %rcx, %rcx
    jz      2f                      /* skip main loop if n < 16 */

    /* r8 = n % 16 */
    mov     %rdi, %r8
    and     $15, %r8

1:  /* Main vector loop: process 16 doubles (4 YMM registers) per iteration */
    vmovupd (%rsi), %ymm5
    vmovupd 32(%rsi), %ymm6
    vmovupd 64(%rsi), %ymm7

    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add     $128, %rsi
    dec     %rcx
    jnz     1b

2:  /* Vector remainder loop: process 4 doubles per iteration while r8 >= 4 */
    cmp     $4, %r8
    jl      4f                      /* jump to scalar remainder if less than 4 */

3:  vmovupd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    add     $32, %rsi
    sub     $4, %r8
    cmp     $4, %r8
    jge     3b

4:  /* Scalar remainder loop: process 1 double per iteration while r8 > 0 */
    test    %r8, %r8
    jz      6f

5:  vmovsd  (%rsi), %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    add     $8, %rsi
    dec     %r8
    jnz     5b

    /* Add scalar remainder (in xmm5) to vector remainder accumulator (ymm4) */
    vaddsd  %xmm5, %xmm4, %xmm4

6:  /* Horizontal reduction of the five accumulators (ymm0..ymm4) */
    vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 += ymm1 */
    vaddpd  %ymm3, %ymm2, %ymm2     /* ymm2 += ymm3 */
    vaddpd  %ymm2, %ymm0, %ymm0     /* ymm0 += ymm2 */
    vaddpd  %ymm4, %ymm0, %ymm0     /* ymm0 += ymm4 */

    /* Horizontal add within ymm0 (two 128-bit lanes) */
    vhaddpd %ymm0, %ymm0, %ymm0     /* ymm0[0]=sum0+sum1, ymm0[2]=sum2+sum3 */
    vhaddpd %ymm0, %ymm0, %ymm0     /* ymm0[0]=total sum */

    /* Square root of the low 64 bits (total sum) */
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret

.size nrm2, .-nrm2
