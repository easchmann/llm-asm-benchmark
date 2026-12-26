    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # n in %rdi, x in %rsi
    # Returns double in %xmm0

    vxorpd %ymm0, %ymm0, %ymm0      # accumulator = 0.0 (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1      # second accumulator for 8-wide unroll

    xorl %eax, %eax                 # i = 0

    # Main loop processes 8 doubles at a time if n >= 8
    movq %rdi, %rcx
    shrq $3, %rcx                   # count = n / 8
    testq %rcx, %rcx
    je .Ltail

.Lloop8:
    # Load 8 doubles from x[i]
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3

    vmulpd %ymm2, %ymm2, %ymm2
    vmulpd %ymm3, %ymm3, %ymm3

    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1

    addq $8, %rax
    decq %rcx
    jne .Lloop8

    # Combine the two accumulators
    vaddpd %ymm1, %ymm0, %ymm0

    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0     # now sum in low 64 bits of xmm0

    # Handle remaining elements if any (n % 8)
.Ltail:
    movq %rdi, %rcx
    andq $7, %rcx                   # rem = n % 8
    testq %rcx, %rcx
    je .Ldone

.Lloop1:
    movsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rax
    decq %rcx
    jne .Lloop1

.Ldone:
    sqrtsd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
