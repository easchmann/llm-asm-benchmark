.section .text
.globl nrm2
nrm2:
    # Arguments: rdi = n, rsi = x (pointer to array of doubles)
    
    # Initialize accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Check if n <= 0 (shouldn't happen per spec, but safe)
    test %rdi, %rdi
    jle .L_sqrt_and_return
    
    # Calculate number of complete 4-element chunks
    mov %rdi, %rcx
    shr $2, %rcx        # rcx = n / 4
    
    xor %rax, %rax      # Index counter
    
    # Process complete 4-element chunks with AVX2
    test %rcx, %rcx
    jz .L_handle_remainder
    
.L_chunk_loop:
    # Load 4 doubles, square them, add to sum
    vmovapd (%rsi, %rax, 8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1     # Square all 4 elements
    vaddpd %ymm1, %ymm0, %ymm0     # Add to running sum
    
    add $4, %rax
    cmp %rcx, %rax
    jl .L_chunk_loop
    
.L_handle_remainder:
    # Handle remaining 0-3 elements
    mov %rdi, %rcx
    and $3, %rcx        # rcx = n % 4
    
    test %rcx, %rcx
    jz .L_horizontal_sum
    
    # Process remaining elements with scalar operations
    xorpd %xmm2, %xmm2  # Scalar accumulator
    
.L_scalar_loop:
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm2
    
    add $1, %rax
    sub $1, %rcx
    jne .L_scalar_loop
    
    # Add scalar result to vector sum
    vaddsd %xmm2, %xmm0, %xmm0
    
.L_horizontal_sum:
    # Sum all 4 lanes in ymm0
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    
    # Add the two remaining elements
    vpsrldq $8, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
.L_sqrt_and_return:
    # Take square root of the sum
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
