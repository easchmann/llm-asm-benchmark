.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # Return result in xmm0
    
    # Check if n <= 0
    test    %rdi, %rdi
    jle     .L_zero
    
    # Initialize vector accumulator (ymm0) and scalar accumulator (xmm1) to 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1
    
    # Calculate number of 4-element chunks
    mov     %rdi, %rax
    shr     $2, %rax                # rax = n / 4
    
    test    %rax, %rax
    jz      .L_scalar               # Skip vector loop if n < 4
    
    xor     %rcx, %rcx              # rcx = element index
    
.L_vector_loop:
    # Load 4 consecutive doubles
    vmovupd (%rsi, %rcx, 8), %ymm2
    
    # Square each element
    vmulpd  %ymm2, %ymm2, %ymm2
    
    # Accumulate
    vaddpd  %ymm2, %ymm0, %ymm0
    
    # Move to next 4 elements
    add     $4, %rcx
    dec     %rax
    jnz     .L_vector_loop
    
.L_scalar:
    # Process remaining elements (n % 4)
    mov     %rdi, %rax
    and     $3, %rax                # rax = n % 4
    
    test    %rax, %rax
    jz      .L_sum_and_sqrt
    
.L_scalar_loop:
    movsd   (%rsi, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    
    inc     %rcx
    dec     %rax
    jnz     .L_scalar_loop
    
.L_sum_and_sqrt:
    # Sum the 4 elements in ymm0
    # Extract high 128 bits (elements 2 and 3)
    vextractf128 $1, %ymm0, %xmm2
    
    # Add to low 128 bits (elements 0 and 1)
    vaddpd  %xmm2, %xmm0, %xmm0
    
    # Horizontal add to combine the two remaining doubles
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Add the scalar accumulator
    addsd   %xmm1, %xmm0
    
    # Compute and return sqrt
    sqrtsd  %xmm0, %xmm0
    ret
    
.L_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, . - nrm2
