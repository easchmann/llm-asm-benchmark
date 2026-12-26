    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # Compute n & -4
    movq    $-4, %rax
    andq    %rdi, %rax
    movq    %rax, %r8        # r8 = n_aligned = n & -4

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    movq    $0, %rcx
.Lvec_loop:
    cmpq    %rcx, %r8
    jge     .Lvec_done

    lea     (%rsi, %rcx, 8), %rax   # &x[i]
    lea     (%rdx, %rcx, 8), %r9    # &y[i]

    vmovupd (%rax), %ymm1
    vmulupd (%r9), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd    %xmm1, %ymm0, %ymm0   # ymm0 = [s0+s2, s1+s3, s2, s3]
    # Now reduce the two 128-bit halves
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3] (upper of the result? no, we need [s1+s3])
    # Wait, after vaddpd %xmm1, %ymm0, %ymm0:
    # ymm0 lane 0 = ymm0[0] + xmm1[0] = s0 + s2
    # ymm0 lane 1 = ymm0[1] + xmm1[1] = s1 + s3
    # ymm0 lane 2 = s2 (unchanged? No, vaddpd with xmm1 as source)
    # Actually, vaddpd %xmm1, %ymm0, %ymm0 adds xmm1 to the lower 128 bits of ymm0.
    # So ymm0 = [s0+s2, s1+s3, s2, s3]
    # We need to add the two lower 128-bit halves.
    # Let's use a different approach.
    
    # Let me redo the reduction properly.
    # ymm0 = [s0, s1, s2, s3]
    # Step 1: vaddpd %xmm1, %ymm0, %ymm0 where xmm1 = upper 128 bits of ymm0
    # This gives ymm0 = [s0+s2, s1+s3, s2, s3]
    # Now we want the sum of s0+s2 and s1+s3, i.e., the lower 64 bits of ymm0 lane 0 and lane 1.
    
    # Simpler: 
    # vextractf128 $1, %ymm0, %xmm1  # xmm1 = [s2, s3]
    # vaddpd %xmm1, %ymm0, %ymm0     # ymm0 = [s0+s2, s1+s3, s2, s3]
    # Now take lower 128 bits: vextractf128 $0, %ymm0, %xmm0  # xmm0 = [s0+s2, s1+s3]
    # Then: 
    # movhlps %xmm0, %xmm1           # xmm1 = [s1+s3, s1+s3]
    # vaddsd %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2+s1+s3, ...]
    
    # But I already have ymm0. Let me just redo:
    
    # Actually, let's use the correct sequence:
    # 1. vextractf128 $1, %ymm0, %xmm1
    # 2. vaddpd %xmm1, %ymm0, %ymm0
    # 3. vextractf128 $0, %ymm0, %xmm0
    # 4. movhlps %xmm0, %xmm1
    # 5. vaddsd %xmm1, %xmm0, %xmm0
    
    # But I need to be careful. Let me just use the correct instructions.
    
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd    %xmm1, %ymm0, %ymm0   # ymm0 = [s0+s2, s1+s3, s2, s3]
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = [s0+s2, s1+s3]
    movhlps   %xmm0, %xmm1           # xmm1 = [s1+s3, s1+s3]
    vaddsd    %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s1+s2+s3, ...]

    # Scalar loop from n_aligned to n-1
    movq    %r8, %rax        # rax = current index (start of scalar part)
    movq    %rdi, %rcx       # rcx = n (end)

.Lscalar_loop:
    cmpq    %rax, %rcx
    jge     .Ldone

    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  (%rdx, %rax, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
