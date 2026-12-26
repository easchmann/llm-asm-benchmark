.globl nrm2
nrm2:
    # rdi = n (long, number of elements)
    # rsi = x (const double*, pointer to array)
    # Returns the Euclidean norm in %xmm0
    
    # Initialize accumulator to zero
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Calculate number of 4-element chunks
    mov %rdi, %rcx
    shr $2, %rcx          # rcx = n / 4
    test %rcx, %rcx
    jz .remainder
    
    # Process 4 elements per iteration
    xor %rax, %rax        # index = 0
    
.loop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    dec %rcx
    jnz .loop4
    
.remainder:
    # Process remaining 0-3 elements
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .sum
    
.loop1:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rcx
    jnz .loop1
    
.sum:
    # Sum the 4 elements in ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Compute and return the square root
    sqrtsd %xmm0, %xmm0
    ret
