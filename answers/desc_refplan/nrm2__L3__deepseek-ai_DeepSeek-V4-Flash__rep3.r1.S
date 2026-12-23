.globl nrm2
.text

nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      # zero accumulator

    # Compute vector count: rax = n & -4 (multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax

    # Vector loop (i in rcx = 0 .. rax-1, step 4)
    xorl %ecx, %ecx
    cmpq %rax, %rcx
    jge .Lscalar_pre

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1   # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1       # square
    vaddpd %ymm1, %ymm0, %ymm0       # accumulate
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop

.Lscalar_pre:
    # Reduce ymm0 to low lane
    vextractf128 $1, %ymm0, %xmm1    # high 128 -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0       # add low and high 128

    # Now xmm0 has sum of all 4 lanes in 128 bits.
    # We need to sum the two 64-bit lanes in the lower 128.
    # Use unpckhpd to get the high 64 bits into xmm1
    vunpckhpd %xmm0, %xmm0, %xmm1    # xmm1 = [xmm0[1], xmm0[1]]
    vaddsd %xmm1, %xmm0, %xmm0       # xmm0[0] = xmm0[0] + xmm0[1]

    # Scalar tail: rcx = rax, while rcx < n
    cmpq %rdi, %rcx
    jge .Lsqrt

.Lscalar_loop:
    movsd (%rsi, %rcx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
