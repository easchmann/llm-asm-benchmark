.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    
    # Initialize sum accumulator with 4 zeros (256-bit register for 4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Calculate number of 4-element chunks
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Lscalar
    
    # Process 4 doubles at a time
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1  # Square all 4 elements
    vaddpd %ymm1, %ymm0, %ymm0  # Add to accumulator
    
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
    vaddsd %xmm1, %xmm0, %xmm0  # Add to low 64 bits of ymm0
    
    add $8, %rsi
    dec %rax
    jmp .Lscalar_loop
    
.Ldone:
    # Horizontal sum: sum all 4 elements in ymm0 into the low 64 bits of xmm0
    # ymm0 contains [a, b, c, d], xmm0 is the low 128 bits [a, b]
    
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [c, d]
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    
    # Permute to swap elements and add again
    vpermilpd $1, %xmm0, %xmm1     # xmm1 = [b+d, a+c]
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0[0] = a+b+c+d
    
    # Take square root of the sum
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    ret
