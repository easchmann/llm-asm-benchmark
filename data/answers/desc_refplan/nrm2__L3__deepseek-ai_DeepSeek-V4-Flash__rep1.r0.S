    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Argument: n in rdi, x in rsi
    # Result: xmm0

    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = 0

    # Precompute number of vector iterations: n & -4 (floor to multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax                  # rax = n & ~3

    # Vector loop
    xorl %ecx, %ecx                 # i = 0
    testq %rax, %rax
    je .Lscalar                     # if no vector iterations, go to scalar

.Lvector:
    vmovupd (%rsi, %rcx, 8), %ymm1  # load x[i..i+3]
    vmulpd %ymm1, %ymm1, %ymm1      # square each element
    vaddpd %ymm1, %ymm0, %ymm0      # accumulate
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector

    # Reduce ymm0 into xmm0 (low lane)
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # add lanes 2+3 to lanes 0+1
    vmovhlps %xmm0, %xmm0, %xmm1    # move high 64 bits of low 128 to low of xmm1
    vaddsd %xmm1, %xmm0, %xmm0      # add lane 1 to lane 0

.Lscalar:
    # Scalar tail
.Lscalar_loop:
    cmpq %rcx, %rdi                 # i < n ?
    jle .Ldone
    movsd (%rsi, %rcx, 8), %xmm1    # load x[i]
    mulsd %xmm1, %xmm1              # square
    addsd %xmm1, %xmm0              # accumulate
    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    sqrtsd %xmm0, %xmm0             # sqrt of accumulated sum
    vzeroupper
    ret
    .size nrm2, .-nrm2
