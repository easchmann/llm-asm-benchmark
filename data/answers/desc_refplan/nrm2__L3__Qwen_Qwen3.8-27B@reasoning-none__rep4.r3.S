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
    vmovlpd   %ymm0, %xmm0          # xmm0 = [a+c, b+d]
    
    # Now add the two doubles in xmm0
    # xmm0 = [s0, s1] where s0 = a+c, s1 = b+d
    # We want s0 + s1
    # Shuffle to swap, then add
    vpermilpd $0x01, %xmm0, %xmm1   # xmm1 = [s1, s0]
    vaddpd    %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s1, s1+s0]
    vmovsd    %xmm0, %xmm0          # ensure only low double matters (xmm0 low = s0+s1)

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
