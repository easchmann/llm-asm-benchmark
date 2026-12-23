.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    
    # Initialize sum accumulator in xmm0
    vxorpd %xmm0, %xmm0, %xmm0
    
    # Calculate number of 4-element chunks
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Lscalar
    
    # Process 4 doubles at a time
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1  # Square all 4 elements [a, b, c, d]
    
    # Horizontal sum of ymm1 into xmm1[0]
    vextractf128 $1, %ymm1, %xmm2  # xmm2 = [c, d]
    vaddpd %xmm2, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
    vpermilpd $1, %xmm1, %xmm2     # xmm2 = [b+d, a+c]
    vaddpd %xmm2, %xmm1, %xmm1     # xmm1[0] = a+b+c+d
    
    vaddsd %xmm1, %xmm0, %xmm0  # Add to accumulator
    
    add $32, %rsi               # Move to next 4 doubles
    dec %rcx
    jnz .Lvector_loop
    
.Lscalar:
    # Process remaining 0-3 elements
    mov %rdi, %rax
    and $3, %rax                # rax = n mod 4
    
.Lscalar_loop:
    test %rax, %rax
    jz .Ldone
    
    vmovsd (%rsi), %xmm1        # Load 1 double
    vmulsd %xmm1, %xmm1, %xmm1  # Square element
    vaddsd %xmm1, %xmm0, %xmm0  # Add to accumulator
    
    add $8, %rsi
    dec %rax
    jmp .Lscalar_loop
    
.Ldone:
    # Take square root of the sum
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    ret
