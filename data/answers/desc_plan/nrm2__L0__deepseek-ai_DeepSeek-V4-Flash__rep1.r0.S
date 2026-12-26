    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # n in %rdi, x in %rsi
    # zero vector accumulator ymm0
    vxorpd %ymm0, %ymm0, %ymm0

    # compute vector_count = n / 4
    movq %rdi, %rcx
    shrq $2, %rcx                # rcx = n / 4

    # main vector loop (4 doubles at a time)
    testq %rcx, %rcx
    jz .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    decq %rcx
    jnz .Lvector_loop

    # horizontal sum of ymm0: extract high 128, add to low
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # horizontal add within 128-bit accumulator
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lremainder:
    # remainder = n & 3
    movq %rdi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .Ldone

.Lremainder_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rcx
    jnz .Lremainder_loop

.Ldone:
    sqrtsd %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
