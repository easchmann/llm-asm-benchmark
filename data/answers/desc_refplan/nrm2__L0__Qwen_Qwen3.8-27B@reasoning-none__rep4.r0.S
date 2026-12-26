    .globl nrm2
    .text
    .p2align 4

nrm2:
    # rdi = n, rsi = x
    # We'll use:
    # rdi = n (save it)
    # rsi = x (pointer)
    # rax = number of elements processed by vector (n & -4)
    # rcx = index
    # r8  = temporary

    movq    %rdi, %r8          # r8 = n

    # Start scalar accumulator
    xorps   %xmm0, %xmm0       # xmm0 = 0 (will hold final sum, but we'll use ymm for vector)

    # Check if we can do vector processing
    cmpq    $4, %r8
    jl      .Lskip_vector      # if n < 4, skip vector

    # Vector part
    andq    $-4, %r8, %rax     # rax = n & -4 (number of elements in vector part)
    
    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = 0 (vector accumulator)
    xorl    %ecx, %ecx           # i = 0

.Lvector_loop:
    # Load 4 doubles from x + 8*ecx
    leaq    (%rsi, %rcx, 8), %rdx
    vmovupd (%rdx), %ymm1        # Load 4 doubles
    
    # Square and accumulate
    vpmulsd %ymm1, %ymm1, %ymm1  # ymm1 = ymm1 * ymm1
    vaddps  %ymm1, %ymm0, %ymm0  # ymm0 += ymm1
    
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

    # Reduce ymm0 to scalar
    # ymm0 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm0, %ymm1   # ymm1 = [d2, d3, ...]
    vmovlpd   %ymm0, %xmm0          # xmm0 = [d0, d1]
    vaddpd    %xmm1, %xmm0, %xmm0   # xmm0 = [d0+d2, d1+d3]
    
    # Sum the two elements
    vshufpd   $1, %xmm0, %xmm0, %xmm1  # xmm1 = [d1+d3, d0+d2]
    vaddpd    %xmm1, %xmm0, %xmm0       # xmm0 = [d0+d1+d2+d3, d0+d1+d2+d3]
    
    # Now xmm0 has the sum in both lanes. Move to ymm0 for consistency? No, we'll use xmm.
    # Move to a temporary or just use xmm0
    # But we need to add this to any previous scalar accumulation... 
    # Actually in this design, the vector part IS the full n&-4 elements, 
    # and the scalar part handles the rest. So we start scalar with 0 
    # and add the vector result.
    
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
