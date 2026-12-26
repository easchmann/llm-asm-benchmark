.globl dot
dot:
    # Arguments: rdi = n, rsi = x, rdx = y
    # Returns: xmm0 = dot product
    
    vxorpd %xmm0, %xmm0, %xmm0
    test %rdi, %rdi
    jz done
    
    cmp $4, %rdi
    jl all_scalar
    
    # Vectorized path: process 4 elements at a time
    vxorpd %ymm1, %ymm1, %ymm1
    
    mov %rdi, %rax
    shr $2, %rax                # rax = n / 4
    shl $2, %rax                # rax = (n / 4) * 4 (number of vectorized elements)
    
    xor %rcx, %rcx              # rcx = element index
    
v_loop:
    cmp %rax, %rcx
    jge v_done
    
    vmovupd (%rsi,%rcx,8), %ymm2    # Load 4 elements from x
    vmovupd (%rdx,%rcx,8), %ymm3    # Load 4 elements from y
    vmulpd %ymm2, %ymm3, %ymm4      # Multiply element-wise
    vaddpd %ymm4, %ymm1, %ymm1      # Accumulate
    
    add $4, %rcx
    jmp v_loop
    
v_done:
    # Horizontal sum of 4 doubles in ymm1
    vextractf128 $1, %ymm1, %xmm2   # Extract upper 128 bits
    vaddpd %xmm2, %xmm1, %xmm1      # Add to lower 128 bits
    
    # Sum the remaining 2 doubles in xmm1
    movsd %xmm1, %xmm2              # Save low element
    psrldq $8, %xmm1                # Shift to get high element in low position
    addsd %xmm2, %xmm0              # Add low element to result
    addsd %xmm1, %xmm0              # Add high element to result
    
    # Process remaining elements (n % 4)
s_loop:
    cmp %rdi, %rcx
    jge done
    
    vmovsd (%rsi,%rcx,8), %xmm2     # Load x[rcx]
    vmovsd (%rdx,%rcx,8), %xmm3     # Load y[rcx]
    vmulsd %xmm2, %xmm3, %xmm2      # Multiply
    vaddsd %xmm2, %xmm0, %xmm0      # Accumulate
    
    add $1, %rcx
    jmp s_loop
    
all_scalar:
    # Process all n elements one at a time
    xor %rcx, %rcx
    jmp s_loop
    
done:
    ret
