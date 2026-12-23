# axpy: y[i] = y[i] + a * x[i] for i in [0, n)
# System V x86-64: rdi=n, rsi=x, rdx=y, xmm0=a
# Uses AVX (YMM) for the vectorized part, scalar for the remainder.

.text
.globl axpy
.type axpy, @function

axpy:
    # Arguments:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    #   xmm0 = a

    # Compute n rounded down to a multiple of 4
    # rax = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = largest multiple of 4 <= n

    # Broadcast a into all four lanes of ymm0
    # We need to create [a, a, a, a] from the scalar in xmm0 (lower 64 bits)

    # 1. Move a to xmm1 low 64 bits (zero extends upper 64 bits of xmm1)
    vmovq   %xmm0, %xmm1       # xmm1 = [a, 0] (vmovq is alias for vmovq xmm, xmm)
    # Actually, we can use vcastps or just vmovq. Let's use a simpler broadcast.
    # Alternative: use vmovq to copy the 64-bit value, then shuffle.
    # Or better: use the fact that we can broadcast from a 64-bit memory or use vshufpd.
    # Let's stick to a reliable method:
    # xmm0 contains a in the low 64 bits.
    # vmovq %xmm0, %xmm1 puts a in low 64 bits of xmm1, high 64 bits are unchanged (but vmovq zero-extends? No, vmovq is 64-bit move, it doesn't zero-extend. Wait, in AVX, vmovq is 64-bit. Let's use vextractf128? No.
    # Let's use a different broadcast strategy that is simpler.
    # 
    # Actually, the simplest way to broadcast a double to YMM is:
    # 1. vmovq %xmm0, %xmm1  # xmm1[63:0] = a
    # 2. vinsertf128 $1, %xmm1, %ymm0, %ymm0 # ymm0[127:64] = xmm1[63:0] = a
    #    ymm0 = [a, 0, 0, a] if we assume ymm0 was [0,0,0,a] or something? No.
    #    Let's do it step by step.
    # 
    # Correct broadcast:
    # vmovq %xmm0, %xmm1       # xmm1[63:0] = a
    # vmovq %xmm1, %ymm0       # This is not valid. vmovq is 64-bit.
    # 
    # Let's use:
    # vmovq %xmm0, %xmm1       # xmm1[63:0] = a
    # vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0[127:64] = xmm1[63:0] = a, ymm0[63:0] = 0 (if ymm0 was zero)
    # But we don't know if ymm0 is zero. Let's zero it first? No, we can use vmovdqu.
    # 
    # Better approach:
    # vmovsd %xmm0, %xmm1      # xmm1[63:0] = a
    # vshufpd $0x11, %xmm1, %xmm1, %xmm1  # xmm1 = [a, a]
    # vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0[127:64] = [a, a]
    # vinsertf128 $0, %xmm1, %ymm0, %ymm0  # ymm0[63:0] = [a, a]
    # This is clean and correct.

    vmovsd  %xmm0, %xmm1       # xmm1[63:0] = a
    vshufpd $0x11, %xmm1, %xmm1, %xmm1  # xmm1 = [a, a]
    vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0[127:64] = [a, a], ymm0[63:0] = 0 (if ymm0 was 0, but it's not necessarily)
    # Wait, vinsertf128 doesn't zero the other part. It inserts the 128-bit value into the specified part.
    # So if ymm0 had garbage in the low part, it stays.
    # We need to make sure the low part is also [a, a].
    # vinsertf128 $0, %xmm1, %ymm0, %ymm0  # ymm0[63:0] = [a, a]
    # Now ymm0 = [a, a, a, a]

    vinsertf128 $0, %xmm1, %ymm0, %ymm0  # ymm0[63:0] = [a, a]
    # Now ymm0 = [a, a, a, a]

    # The loop.
    # rax = n & -4 (multiple of 4)
    # rdi = n
    # rsi = x
    # rdx = y
    # rcx = index (element count)

    # Vector loop
    # i = 0
    # while (i < rax)
    #   y[i..i+3] += a * x[i..i+3]
    #   i += 4
    
    # Scalar loop
    # while (i < rdi)
    #   y[i] += a * x[i]
    #   i += 1

    # Note: The plan says "ymm1 is a temporary".
    # We will use ymm1 for the vector loop operations.

    xorl    %ecx, %ecx          # i = 0

    # Vector loop
    .Lvec_loop:
        cmpq    %rcx, %rax
        jge     .Lvec_done
        
        # Load x[4*i ... 4*i+3]
        vmovupd (%rsi, %rcx, 8), %ymm1
        # Multiply by a (ymm0)
        vmulpd  %ymm0, %ymm1, %ymm1
        # Load y[4*i ... 4*i+3] and add
        vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1
        # Store back to y
        vmovupd %ymm1, (%rdx, %rcx, 8)
        
        addq    $4, %rcx
        jmp     .Lvec_loop
    
    .Lvec_done:
        # Scalar loop for remaining elements
        # rcx is now at 4 * (n/4)
        # We need to process from rcx to n (rdi)
        
    .Lscalar_loop:
        cmpq    %rcx, %rdi
        jge     .Lscalar_done
        
        # y[i] = y[i] + a * x[i]
        # Use scalar AVX instructions
        vmulsd  (%rsi, %rcx, 8), %xmm0, %xmm1
        vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx, %rcx, 8)
        
        addq    $1, %rcx
        jmp     .Lscalar_loop
    
    .Lscalar_done:
        vzeroupper
        ret

.size axpy, .-axpy
