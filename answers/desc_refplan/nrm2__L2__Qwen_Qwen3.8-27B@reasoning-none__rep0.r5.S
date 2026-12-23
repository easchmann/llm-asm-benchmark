    .globl nrm2
    .type nrm2, @function

nrm2:
    # n in rdi, x in rsi
    # Result in xmm0

    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = [0,0,0,0]

    # Check if n >= 4
    cmpq    $4, %rdi
    jb      .Lonly_scalar

    # rax = n & ~3 (number of elements to process in vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Vector loop: process 4 doubles at a time
    # Using rdx as element index
    xorl    %edx, %edx

.Lvec_loop:
    # Load 4 doubles (32 bytes) from x + 8*rdx
    vmovupd (%rsi, %rdx, 8), %ymm1
    # Square each element
    vmulpd  %ymm1, %ymm1, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0
    # Increment index
    addq    $4, %rdx
    # Loop while rdx < rax
    cmpq    %rax, %rdx
    jl      .Lvec_loop

    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [a, b, c, d] where a,b are in low 128 bits, c,d in high 128 bits
    vextractf128 $1, %ymm0, %xmm1
    # Add low and high 128-bit parts
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [a+c, b+d]

    # Now reduce [p, q] where p = low double (a+c), q = high double (b+d)
    # Swap the two double-precision elements using pshufd on 32-bit chunks
    # Actually, we can use a simpler approach:
    # Add the two 64-bit lanes in xmm0
    # Move the high 64 bits to a temp and add
    movhlps %xmm0, %xmm1         # xmm1 = [p, p] (high 64 bits broadcast to both? No)
    # Actually movhlps: xmm1[63:0] = xmm0[127:64], xmm1[127:64] = xmm0[127:64]
    # So xmm1 = [q, q]
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [p+q, q+q] -> low lane is p+q

    # Set up scalar loop for remaining elements
    # rax = number of elements processed in vector loop (multiple of 4)
    # Start from element rax to n-1
    leaq    (%rsi, %rax, 8), %r8   # r8 = &x[rax]
    movq    %rax, %rdx              # rdx = current element index

.Lscalar_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rdx
    addq    $8, %r8
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lonly_scalar:
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
    leaq    (%rsi), %r8

.Lscalar_loop2:
    cmpq    %rdi, %rdx
    jge     .Ldone2
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rdx
    addq    $8, %r8
    jmp     .Lscalar_loop2

.Ldone2:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
