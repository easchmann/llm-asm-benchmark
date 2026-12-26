    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Return in xmm0
    
    # Clear vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Compute rax = n & -4 for vector loop bound
    movq %rdi, %rax
    andq $-4, %rax
    
    # Vector loop counter i in rcx
    xorl %ecx, %ecx
    
    # Check if vector loop should run
    testq %rax, %rax
    je .Lscalar_loop
    
.Lvector_loop:
    # Load x[i..i+3] and y[i..i+3], multiply, add
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop
    
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Add upper and lower 64-bit lanes
    vmovapd %xmm0, %xmm1
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    # Now xmm0 contains the full vector sum
    
.Lscalar_loop:
    # Scalar loop: i from rcx while i < n
    cmpq %rdi, %rcx
    jge .Ldone
    
    # xmm0 += x[i] * y[i]
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
