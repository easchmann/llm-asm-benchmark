    .text
    .globl dot
    .type dot, @function

dot:
    pushq %rbx
    pushq %r12

    # Save original n
    movq %rdi, %rbx          # rbx = n (for remainder)
    shrq $2, %rdi           # rdi = n / 4 (vector count)
    andq $3, %rbx           # rbx = n % 4 (remainder)

    # Zero vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Main vector loop (4 doubles at a time)
    testq %rdi, %rdi
    jz .Lremainder
.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %rdi
    jnz .Lvec_loop

.Lremainder:
    # Reduce vector accumulator (4 lanes) into scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # now xmm0 contains sum of all 4 lanes

    # Scalar remainder loop
    testq %rbx, %rbx
    jz .Ldone
    vxorpd %xmm3, %xmm3, %xmm3   # zero scalar accumulator
.Lrem_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    addq $8, %rsi
    addq $8, %rdx
    decq %rbx
    jnz .Lrem_loop
    addsd %xmm3, %xmm0

.Ldone:
    popq %r12
    popq %rbx
    ret
.size dot, .-dot
