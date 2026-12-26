    .text
    .p2align 4
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Use the scalar loop for very short vectors.
    cmpq $16, %rdi
    jb .Lsmall_n

    # Four independent accumulators, four doubles per accumulator.
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    .p2align 4
.Lloop16:
    vmovupd   0(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd  32(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd  64(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd  96(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq $128, %rsi
    subq $16, %rdi
    cmpq $16, %rdi
    jae .Lloop16

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # Process complete groups of four remaining elements.
    cmpq $4, %rdi
    jb .Lreduce
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    addq $32, %rsi
    subq $4, %rdi
    cmpq $4, %rdi
    jae .Lloop4

.Lreduce:
    # Reduce the four SIMD lanes to one double in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Zero to three scalar elements remain.
    testq %rdi, %rdi
    jz .Lvector_sqrt
.Ltail:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq $8, %rsi
    decq %rdi
    jnz .Ltail

.Lvector_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lsmall_n:
    xorpd %xmm0, %xmm0
    .p2align 4
.Lsmall_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi
    decq %rdi
    jnz .Lsmall_loop

    sqrtsd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
