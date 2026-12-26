    .text
    .globl dot
    .type dot, @function
dot:
    .cfi_startproc

    // n >= 1 per spec; handle n=0 just in case
    testq %rdi, %rdi
    jz .Lzero

    // tail count = n & 7
    movq %rdi, %rcx
    andq $7, %rcx
    // main count = n >> 3
    movq %rdi, %r8
    shrq $3, %r8

    xorpd %xmm0, %xmm0            // scalar accumulator

    testq %r8, %r8
    jz .Ltail

    // AVX path (unaligned loads)
    vxorpd %ymm2, %ymm2, %ymm2    // acc0
    vxorpd %ymm3, %ymm3, %ymm3    // acc1

.Lloop8:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $64, %rsi
    addq $64, %rdx
    decq %r8
    jnz .Lloop8

    vaddpd %ymm3, %ymm2, %ymm2

    // Horizontal sum of ymm2 -> xmm0
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vmovsd %xmm2, %xmm0

    vzeroupper

.Ltail:
    testq %rcx, %rcx
    jz .Ldone

.Lscalar:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar

.Ldone:
    ret

.Lzero:
    xorpd %xmm0, %xmm0
    ret

    .cfi_endproc
    .size dot, .-dot
