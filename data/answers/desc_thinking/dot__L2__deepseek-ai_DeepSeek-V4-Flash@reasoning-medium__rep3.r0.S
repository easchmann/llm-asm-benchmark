/* dot product: double dot(long n, const double *x, const double *y) */
.text
.globl dot
dot:
    push %rbp
    mov %rsp, %rbp

    /* Initialize four 256-bit accumulators to zero */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    /* rcx = n / 16  (number of 16-element chunks) */
    mov %rdi, %rcx
    shr $4, %rcx
    je  .Lno_16

.Lloop16:
    /* Process 16 elements: 4 blocks of 4 doubles each */
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm6
    vmovupd 32(%rdx), %ymm7
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm8
    vmovupd 64(%rdx), %ymm9
    vmulpd %ymm9, %ymm8, %ymm8
    vaddpd %ymm8, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm10
    vmovupd 96(%rdx), %ymm11
    vmulpd %ymm11, %ymm10, %ymm10
    vaddpd %ymm10, %ymm3, %ymm3

    add $128, %rsi
    add $128, %rdx
    dec %rcx
    jnz .Lloop16

.Lno_16:
    /* r8 = (n & 15) >> 2  = number of remaining 4-element blocks */
    mov %rdi, %r8
    and $15, %r8
    shr $2, %r8
    je  .Lno_4blocks

.Lloop4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    add $32, %rsi
    add $32, %rdx
    dec %r8
    jnz .Lloop4

.Lno_4blocks:
    /* Reduce the four accumulators to a single scalar in xmm0 */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    /* Horizontal sum of the 2 doubles in each 128-bit lane of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* result in xmm0[0] */

    /* r9 = n & 3  = remaining scalar elements */
    mov %rdi, %r9
    and $3, %r9
    je  .Ldone

.Lscalar:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    add $8, %rsi
    add $8, %rdx
    dec %r9
    jnz .Lscalar

.Ldone:
    leave
    ret
