    .globl nrm2
    .type nrm2, @function
nrm2:
    xorl %ecx, %ecx
    movq %rdi, %rax
    andq $-4, %rax

    vpxor %ymm0, %ymm0, %ymm0

    cmpq $4, %rax
    jl .Lskip_vector

.Lvector_loop:
    leaq (%rsi, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %rcx, %rax
    jne .Lvector_loop

.Lskip_vector:
    # Reduce 4 lanes of ymm0 to 1 lane in xmm0
    # vaddpd ymm0, [upper128] + [lower128] -> ymm0
    # Extract upper 128 bits of ymm0
    vextractf128 $1, %ymm0, %xmm1
    # Add upper 128 bits to lower 128 bits of ymm0
    vaddpd %xmm1, %ymm0, %ymm0
    # Now ymm0 has [sum_of_0_1, sum_of_2_3, ...] in lower 128 bits
    # Shuffle: vshufpd 0x1 swaps upper and lower in 128-bit
    # Actually, let's do it differently:
    # After vaddpd, ymm0 lower 128 has x[0]^2+x[2]^2 and x[1]^2+x[3]^2
    # Wait, no. ymm0 had [x0^2, x1^2, x2^2, x3^2]
    # After extract+add: lower 128 has [x0^2+x2^2, x1^2+x3^2]
    # Now we need to add these two: x0^2+x2^2+x1^2+x3^2
    # Shuffle the lower 128 bits
    vshufpd $0x1, %ymm0, %ymm0, %xmm1
    # xmm1 now has [x1^2+x3^2, x0^2+x2^2]
    vaddpd %xmm1, %ymm0, %ymm0
    # Now ymm0 lower 128 has [total, total, ?, ?]
    # Extract the low 64 bits
    vmovapd %xmm0, %xmm0

    cmpq %rcx, %rdi
    je .Ldone

.Lscalar_loop:
    vmovsd (%rsi, %rcx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %rcx
    cmpq %rcx, %rdi
    jl .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
