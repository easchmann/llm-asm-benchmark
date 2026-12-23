    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments: rdi = n, rsi = pointer to x
    # Returns: xmm0 = Euclidean norm
    
    push    %rbp
    mov     %rsp, %rbp
    
    # Handle potential unaligned access for vector loads
    vxorpd  %ymm0, %ymm0, %ymm0    # Accumulator (8 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1    # Second accumulator (if needed)
    
    # Check if n >= 8
    cmp     $8, %rdi
    jl      .Lscalar
    
    # Process 8 elements at a time with AVX2
    mov     %rdi, %rax
    xor     %rdx, %rdx
    mov     $8, %rcx
    div     %rcx                   # rax = quotient, rdx = remainder
    
    # Loop for full 8-element blocks
    test    %rax, %rax
    jz      .Lafter_vec
    mov     %rax, %rcx             # Number of full blocks
    
.Lvec_loop:
    vmovupd (%rsi), %ymm2          # Load 8 doubles
    vmulpd  %ymm2, %ymm2, %ymm2    # Square each
    vaddpd  %ymm2, %ymm0, %ymm0    # Accumulate
    add     $64, %rsi              # Move pointer by 8 doubles
    dec     %rcx
    jnz     .Lvec_loop
    
    # Reduce ymm0 into 4 double lanes, then combine with ymm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0    # Now xmm0 has upper+lower halves
    vhaddpd %xmm0, %xmm0, %xmm0    # Horizontal add
    vhaddpd %xmm0, %xmm0, %xmm0    # Done: xmm0[0] = sum of 8 squares
    
    # Handle remainder
.Lafter_vec:
    mov     %rdx, %rcx             # Remainder count
    test    %rcx, %rcx
    jz      .Lfinish
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    inc     %rsi
    dec     %rcx
    jz      .Ladd_rem
    
    # Handle remaining scalar elements with loop
.Lscalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop
    
.Ladd_rem:
    # Add remainder to main sum
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lfinish
    
.Lscalar:
    # Small n (less than 8) - just scalar loop
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdi, %rcx
.Lscalar_only:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_only
    jmp     .Lsqrt
    
.Lfinish:
    # xmm0 already contains sum of squares
    
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt
    
    pop     %rbp
    ret
    .size nrm2, .-nrm2
