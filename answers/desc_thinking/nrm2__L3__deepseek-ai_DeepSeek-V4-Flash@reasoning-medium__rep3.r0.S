.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = pointer to x
    vxorpd %xmm2, %xmm2, %xmm2          # scalar accumulator for sum of squares

    movq %rdi, %rcx
    shrq $3, %rcx                        # number of 8-element chunks
    andq $7, %rdi                        # remaining elements

    testq %rcx, %rcx
    jz .Lremainder

    # vector accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

.Lloop8:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    addq $64, %rsi
    decq %rcx
    jnz .Lloop8

    # combine and reduce vector sums
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2

.Lremainder:
    testq %rdi, %rdi
    jz .Ldone

.Lremainder_loop:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2
    addq $8, %rsi
    decq %rdi
    jnz .Lremainder_loop

.Ldone:
    sqrtsd %xmm2, %xmm0
    ret
.size nrm2, .-nrm2
