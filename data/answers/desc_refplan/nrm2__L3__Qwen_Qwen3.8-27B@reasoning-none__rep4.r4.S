    .globl nrm2
    .type nrm2, @function
    .p2align 4

nrm2:
    # rdi = n, rsi = x
    # Return value in xmm0
    # System V calling convention: caller-saved registers can be used freely

    movq    %rdi, %rcx        # rcx = n (preserve for scalar loop)
    movq    %rsi, %r8         # r8 = x pointer

    # Compute vector bound: n & ~3
    movq    %rcx, %rax
    andq    $-4, %rax         # rax = n & ~3 (largest multiple of 4 <= n)

    # Initialize accumulator to zero
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # Vector loop: process 4 doubles at a time
    xorl    %r10d, %r10d     # r10 = 0 (loop index)

    # If rax == 0, skip vector loop entirely
    testq   %rax, %rax
    je      .Lscalar_start

.Lvector_loop:
    vmovupd (%r8,%r10,8), %ymm1    # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1    # square each element
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    addq    $4, %r10
    cmpq    %rax, %r10
    jl      .Lvector_loop

    # Horizontal reduction of ymm0 to xmm0
    # ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd    %xmm1, %ymm0, %ymm0   # low 128 of ymm0 = [a+c, b+d]
    
    # Now extract the low 128 bits into xmm0
    vmovsd    0(%ymm0), %xmm0       # xmm0 low = a+c (only need low double eventually)
    # Actually, we need both lanes. Let's use vpermilps or extract properly.
    # Better approach: 
    # ymm0 low 128 now = [a+c, b+d]
    # We need to add these two.
    
    # Let's redo: after vaddpd %xmm1, %ymm0, %ymm0, the low 128 bits of ymm0 contain [a+c, b+d]
    # We need to move these two doubles into xmm0 and add them.
    # Use vextractf128 to get the low 128 bits into a 128-bit register? 
    # Actually, vextractf128 extracts 128 bits from a 256-bit register.
    # We want the low 128 bits of ymm0.
    
    # Let's use a different approach:
    # vextractf128 $0, %ymm0, %xmm0  # xmm0 = [a+c, b+d]
    # vpermilpd $0x01, %xmm0, %xmm1  # xmm1 = [b+d, a+c]
    # vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a+c+b+d, ...]
    
    # Let me fix this properly:
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = [a+c, b+d]
    vpermilpd $0x01, %xmm0, %xmm1   # xmm1 = [b+d, a+c]
    vaddpd    %xmm1, %xmm0, %xmm0   # xmm0 = [a+c+b+d, b+d+a+c]

.Lscalar_start:
    # If vector loop was skipped, initialize xmm0 to 0
    testq   %rax, %rax
    jne     .Lscalar_continue

    # rax == 0, so no vector work was done, initialize xmm0 to 0
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    $0, %r10

.Lscalar_continue:
    # Scalar loop: process remaining elements from r10 to n-1
    cmpq    %rcx, %r10
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%r8,%r10,8), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    cmpq    %rcx, %r10
    jl      .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
