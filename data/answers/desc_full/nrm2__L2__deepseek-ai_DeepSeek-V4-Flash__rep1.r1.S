    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments: rdi = n, rsi = pointer to x
    # Returns: xmm0 = Euclidean norm
    
    # Check if n >= 8
    cmp     $8, %rdi
    jl      .Lscalar
    
    # Process 8 elements at a time with AVX2
    mov     %rdi, %rax
    xor     %rdx, %rdx
    mov     $8, %rcx
    div     %rcx                   # rax = quotient, rdx = remainder
    
    vxorpd  %ymm0, %ymm0, %ymm0    # Accumulator for full blocks
    
    # Loop for full 8-element blocks
    test    %rax, %rax
    jz      .Lreduce_and_remainder
    mov     %rax, %rcx             # Number of full blocks
    
.Lvec_loop:
    vmovupd (%rsi), %ymm1          # Load 8 doubles
    vmulpd  %ymm1, %ymm1, %ymm1    # Square each
    vaddpd  %ymm1, %ymm0, %ymm0    # Accumulate
    add     $64, %rsi              # Move pointer by 8 doubles (64 bytes)
    dec     %rcx
    jnz     .Lvec_loop
    
.Lreduce_and_remainder:
    # Reduce ymm0 into a single double in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = lower 4 sums + upper 4 sums
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = (sum0+sum1) + (sum2+sum3)
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0[0] = total sum of 8*rax elements
    
    # Handle remainder (rdx elements)
    test    %rdx, %rdx
    jz      .Lsqrt
    
    mov     %rdx, %rcx
.Lscalar_remainder:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi              # Move pointer by 8 bytes (one double)
    dec     %rcx
    jnz     .Lscalar_remainder
    
    jmp     .Lsqrt
    
.Lscalar:
    # Small n (less than 8) - scalar loop
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdi, %rcx
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop
    
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt
    ret
    
    .size nrm2, .-nrm2
