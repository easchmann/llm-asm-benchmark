    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # xmm0 will hold the accumulator sum of squares.
    xorpd %xmm0, %xmm0

    # Check if n >= 4, otherwise skip vectorized loop.
    cmpq $4, %rdi
    jl .L_scalar_loop

    # Vectorized loop: process 4 elements at a time using AVX.
    movq %rdi, %rcx          # rcx = n (working copy)
    andq $-4, %rcx           # rcx = n & ~3  (largest multiple of 4 <= n)
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0

.L_vector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1   # ymm1 = x[i]^2, ...
    vaddpd %ymm1, %ymm0, %ymm0   # ymm0 += ymm1

    addq $32, %rsi              # 4 doubles = 32 bytes
    subq $4, %rcx
    jnz .L_vector_loop

    # Horizontal sum of YMM0 (4 doubles) into XMM0
    vhaddpd %ymm0, %ymm0, %ymm1  # ymm1[0] = ymm0[0]+ymm0[1], ymm1[1]=ymm0[2]+ymm0[3]
    vperm2f128 $1, %ymm1, %ymm1, %ymm2  # ymm2 = upper 128 bits of ymm1
    vaddpd %ymm1, %ymm2, %ymm3   # ymm3 = ymm1 + ymm2 (lower 128 bits contain sum)
    vmovapd %xmm3, %xmm0        # xmm0 = low 128 bits of ymm3 (this is valid)

    # Remaining elements = n % 4
    movq %rdi, %rax
    andq $3, %rax               # rax = n % 4
    testq %rax, %rax
    jz .L_done                  # if no tail, jump to sqrt

.L_scalar_loop:
.L_scalar_loop_start:
    movsd (%rsi), %xmm1         # load one double
    mulsd %xmm1, %xmm1          # square it
    addsd %xmm1, %xmm0          # accumulate in xmm0
    addq $8, %rsi
    decq %rax
    jnz .L_scalar_loop_start

.L_done:
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
