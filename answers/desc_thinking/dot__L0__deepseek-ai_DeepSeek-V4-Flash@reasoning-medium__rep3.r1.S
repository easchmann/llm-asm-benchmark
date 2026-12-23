    .text
    .globl dot
    .type dot, @function
dot:
    /* rdi = n, rsi = x, rdx = y */
    vxorpd %ymm0, %ymm0, %ymm0   /* accumulator 0 */
    vxorpd %ymm1, %ymm1, %ymm1   /* accumulator 1 */

    /* if n < 8, skip vector loop */
    mov $8, %r8
    cmp %rdi, %r8
    ja .Ltail

.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    add $64, %rsi
    add $64, %rdx
    sub $8, %rdi
    cmp $8, %rdi
    jge .Lloop8

    /* combine accumulators */
    vaddpd %ymm1, %ymm0, %ymm0

.Ltail:
    /* scalar tail */
    vxorpd %xmm1, %xmm1, %xmm1
    test %rdi, %rdi
    jle .Lreduce
.Lscalar:
    movsd (%rsi), %xmm2
    mulsd (%rdx), %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lscalar

.Lreduce:
    /* reduce ymm0 (4 partial sums) to scalar and add tail sum in xmm1 */
    vextractf128 $1, %ymm0, %xmm2   /* high 128 bits */
    vextractf128 $0, %ymm0, %xmm3   /* low 128 bits */
    vaddpd %xmm2, %xmm3, %xmm0      /* pairwise sum */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add */
    addsd %xmm1, %xmm0              /* add scalar tail */
    vzeroupper
    ret
    .size dot, .-dot
