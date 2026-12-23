    .globl nrm2
    .text
    .p2align 4

nrm2:
    # rdi = n, rsi = x
    # System V: double result in xmm0

    # Save n in r8 (caller-saved, safe to use)
    movq    %rdi, %r8          # r8 = n

    # Check if n >= 4 for vector processing
    cmpq    $4, %r8
    jl      .Lskip_vector      # if n < 4, skip vector

    # Vector part: process 4 doubles at a time
    andq    $-4, %r8, %rax     # rax = n & -4 (number of elements in vector part)

    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = 0 (vector accumulator for squares)
    xorl    %ecx, %ecx           # i = 0

.Lvector_loop:
    # Load 4 doubles from x + 8*ecx
    leaq    (%rsi, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm1        # Load 4 doubles

    # Square and accumulate: ymm1 = ymm1 * ymm1; ymm0 += ymm1
    vmulps  %ymm1, %ymm1, %ymm1  # ymm1 = ymm1 * ymm1
    vaddps  %ymm1, %ymm0, %ymm0  # ymm0 += ymm1

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

    # Reduce ymm0 to scalar sum in xmm0
    # ymm0 = [d0, d1, d2, d3]
    # Extract upper 128 bits: [d2, d3]
    vpermilps $0x3210, %ymm0, %ymm0, %ymm0  # Not quite right, let's use vextractf128 properly
    # Actually, let's use vextractf128 correctly:
    # We need to reduce. Let me redo this reduction.

    # Proper reduction of ymm0 (4 doubles) to scalar:
    # Load ymm0 into two xmm halves
    vmovdqu %ymm0, %xmm0           # xmm0 = low 128 bits of ymm0 = [d0, d1]
    vextractf128 $1, %ymm0, %ymm1  # ymm1 = high 128 bits of ymm0 = [d2, d3]

    # Add them: xmm0 = [d0+d2, d1+d3]
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [d0+d2, d1+d3]

    # Now sum the two elements in xmm0
    # Shuffle to get [d1+d3, d0+d2]
    vshufpd $1, %xmm0, %xmm0, %xmm1  # xmm1 = [d1+d3, d0+d2]
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [d0+d1+d2+d3, d0+d1+d2+d3]

    # Set up scalar loop for tail
    movq    %rax, %rcx           # rcx = index to start scalar (which is rax)
    jmp     .Lscalar_loop_start

.Lskip_vector:
    # n < 4, start scalar from 0
    xorps   %xmm0, %xmm0         # xmm0 = 0
    xorl    %ecx, %ecx           # rcx = 0
    jmp     .Lscalar_loop_start

.Lscalar_loop_start:
    # rcx = current index, r8 = n
    # xmm0 has the accumulated sum (from vector or 0)

    # Check if there are elements left
    cmpq    %r8, %rcx
    jge     .Lsqrt

.Lscalar_loop:
    # Load x[rcx]
    leaq    (%rsi, %rcx, 8), %rdx
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1   # xmm1 = x[rcx] * x[rcx]
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0 += xmm1

    addq    $1, %rcx
    cmpq    %r8, %rcx
    jl      .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # xmm0 = sqrt(xmm0)
    vzeroupper
    ret
