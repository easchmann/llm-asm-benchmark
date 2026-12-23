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
    vmovsd  %xmm0, %xmm1       # xmm1 = [a, 0]
    # 2. ymm0 = [a, 0, 0, 0]
    vinsertf128 $0, %xmm1, %ymm0, %ymm0
    # 3. ymm0 = [a, 0, a, 0]
    vinsertf128 $1, %xmm1, %ymm0, %ymm0
    # 4. ymm0 = [a, a, a, a]
    vpermpd $0x00, %ymm0, %ymm0

    # Now, the loop.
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
