    .globl nrm2
    .type nrm2, @function
nrm2:
    # Save n in rax (aligned down to multiple of 4)
    # x is in rsi, n is in rdi
    movq %rdi, %rcx
    xorl %r8d, %r8d      # i = 0
    movq %rdi, %rax
    andq $-4, %rax

    # Zero out ymm0 accumulator
    vpxor %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles at a time
    # Use r8 as index, but we need to be careful with 64-bit
    # Actually, let's use r8d for the index since n is typically small
    # But n could be large. Let's use a 64-bit counter.
    
    # Let me reconsider: use rdx as the loop counter for vector part
    # Start: rdx = 0, process while rdx < rax
    
    xorl %edx, %edx      # i = 0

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
    # ymm0 = [a, b, c, d] where these are sums of squares from each lane
    # We want a + b + c + d
    # Step 1: add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %ymm0, %ymm0
    # Now ymm0 lower 128 = [a+c, b+d]
    # Step 2: shuffle to add the two 64-bit values
    # Use vshufpd to swap: [b+d, a+c, ...]
    vshufpd $0x1, %ymm0, %ymm0, %xmm1
    # xmm1 = [b+d, a+c, ?, ?]
    vaddpd %xmm1, %ymm0, %ymm0
    # Now ymm0 low 128 = [a+b+c+d, a+b+c+d, ?, ?]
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
