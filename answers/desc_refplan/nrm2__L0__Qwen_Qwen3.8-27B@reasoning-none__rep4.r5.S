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
    vmulpd  %ymm1, %ymm1, %ymm1  # ymm1 = ymm1 * ymm1
    vaddpd  %ymm1, %ymm0, %ymm0  # ymm0 += ymm1

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

    # Reduce ymm0 to scalar sum in xmm0
    # ymm0 = [d0, d1, d2, d3]
    # Extract upper 128 bits: [d2, d3]
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 128 bits of ymm0 = [d2, d3]
    
    # Now ymm0 still has all 4 elements, but we need to use the low 128 bits as a 128-bit op
    # We can use vmovapd with xmm operands, but that requires both to be xmm
    # Instead, let's use the fact that we can work with the lower 128 bits
    # Actually, we need to extract the lower 128 bits too. Let me rethink.
    
    # Better approach: use vmovapd to move the whole ymm0 to a 256-bit temp, 
    # but we already have ymm0. Let's use a different reduction strategy.
    
    # Since we have ymm0 = [d0, d1, d2, d3], let's do:
    # xmm1 already has [d2, d3] from vextractf128 $1
    # We need [d0, d1] which is in the low 128 bits of ymm0
    # We can use vmovapd with explicit 128-bit operations
    
    # Actually, let's just reload from memory or use a temporary
    # Simpler: use vextractf128 $0 to get low 128 bits into xmm0
    # But we already overwrote... let me restructure
    
    # Let me redo the reduction properly:
    # First, save the low 128 bits
    # Actually, I'll use a different approach - just use the lower two lanes
    
    # Let me restart the reduction with correct instructions:
    # ymm0 = [d0, d1, d2, d3]
    # We want sum = d0 + d1 + d2 + d3
    
    # Step 1: Add upper and lower 128-bit halves
    # xmm1 = [d2, d3] (already extracted)
    # Need xmm0 = [d0, d1]
    
    # Use vmovapd to move lower 128 bits of ymm0 to xmm0
    # The issue is vmovapd requires matching register types
    # Let's use movapd or vmovapd with proper operands
    
    # Actually, in AVX, we can do:
    # vextractf128 $0, %ymm0, %xmm0  -- but this might conflict with existing xmm0 usage
    # Let me just compute it differently
    
    # Since we need to fix the code, let me use a clean reduction:
    # After the vector loop, ymm0 has [d0, d1, d2, d3]
    
    # Reduce to scalar:
    # Method: shuffle and add
    vshufpd $5, %ymm0, %ymm0, %ymm2  # xmm2 low = [d0, d2], high = [d1, d3]
    vmovapd %xmm2, %ymm3              # ymm3 = [d0, d2, d0, d2] (broadcast low 128)
    vaddpd  %ymm2, %ymm3, %ymm3       # This isn't quite right either
    
    # Let me use the simplest correct approach:
    # Extract both halves and add
    vextractf128 $0, %ymm0, %xmm0     # xmm0 = [d0, d1]
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = [d2, d3]
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [d0+d2, d1+d3]
    
    # Sum the two elements in xmm0
    # Shuffle to swap: xmm1 = [d1+d3, d0+d2]
    vshufpd $1, %xmm0, %xmm0, %xmm1   # xmm1 = [d1+d3, d0+d2]
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [total, total]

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
