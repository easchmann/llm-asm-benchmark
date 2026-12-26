    .globl nrm2
    .type nrm2, @function
nrm2:
    # n in rdi, x in rsi
    # Save n in rcx for scalar loop comparison
    movq %rdi, %rcx

    # rax = n & -4 (largest multiple of 4 <= n)
    movq %rdi, %rax
    andq $-4, %rax

    # Zero out ymm0 accumulator
    vpxor %ymm0, %ymm0, %ymm0

    # Vector loop counter
    xorl %edx, %edx      # i = 0

    # Check if there are at least 4 elements for vector loop
    cmpq $0, %rax
    jle .Lskip_vector

.Lvector_loop:
    # Load 4 doubles from x + 8*i
    leaq (%rsi, %rdx, 8), %r9
    vmovupd (%r9), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    cmpq %rdx, %rax
    jl .Lvector_loop

.Lskip_vector:
    # Reduce 4 lanes of ymm0 to 1 lane
    # ymm0 = [a, b, c, d]
    # Step 1: add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %ymm0, %ymm0
    # Now ymm0 lower 128 = [a+c, b+d]
    # Step 2: shuffle to add the two 64-bit values
    # Use vshufpd to swap: get [b+d, a+c] in xmm1
    vshufpd $0x1, %ymm0, %ymm0, %xmm1
    # xmm1 = [b+d, a+c]
    vaddpd %xmm1, %ymm0, %ymm0
    # Now ymm0 low 128 = [a+b+c+d, ...]
    # Extract to xmm0
    vmovlpd %ymm0, %xmm0

    # Now process remaining elements scalar
    # rdx is the number of elements processed by vector loop
    cmpq %rdx, %rcx
    jge .Ldone

.Lscalar_loop:
    vmovsd (%rsi, %rdx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    cmpq %rdx, %rcx
    jl .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
