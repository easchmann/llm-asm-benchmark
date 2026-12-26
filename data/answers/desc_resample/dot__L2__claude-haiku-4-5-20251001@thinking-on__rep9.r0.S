.globl dot
dot:
    # rdi = n, rsi = x (pointer), rdx = y (pointer)
    # Return result in xmm0 (System V calling convention for double)
    
    cmp $4, %rdi
    jl .Lscalar_init
    
    # Vectorized path for n >= 4: process 4 doubles at a time
    vxorpd %ymm0, %ymm0, %ymm0  # Initialize accumulator to 0
    
    mov %rdi, %rax              # Save original n for remainder calculation
    shr $2, %rdi                # Number of 4-element chunks
    
.Lloop_4:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += x * y (fused multiply-add)
    
    add $32, %rsi               # Move to next 4 elements (4 * 8 bytes)
    add $32, %rdx
    
    dec %rdi
    jnz .Lloop_4
    
    # Horizontal reduction: sum the 4 elements in ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits (elements 2-3)
    vaddpd %xmm1, %xmm0, %xmm0     # Add to lower 128 bits (elements 0-1)
    
    # Now xmm0 has 2 elements; extract and add the high one to the low one
    vunpckhpd %xmm0, %xmm0, %xmm1  # Shuffle to get second element
    vaddsd %xmm1, %xmm0, %xmm0     # Add to get final scalar result
    
    # Handle remainder elements (0-3)
    and $3, %rax                # Remainder count
    test %rax, %rax
    jz .Lreturn
    
    mov %rax, %rcx              # Use rcx for remainder loop counter
    
.Lscalar_loop:
    vmovsd (%rsi), %xmm1        # Load single double from x
    vmovsd (%rdx), %xmm2        # Load single double from y
    vfmadd231sd %xmm2, %xmm1, %xmm0  # xmm0 += x[i] * y[i]
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .Lscalar_loop
    
.Lreturn:
    ret
    
.Lscalar_init:
    # For n < 4: process all elements one at a time
    xorpd %xmm0, %xmm0  # Initialize result to 0
    
.Lscalar_loop_all:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rdi
    jnz .Lscalar_loop_all
    
    ret
