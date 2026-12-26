.text
.globl nrm2

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    
    # Initialize xmm0 = 0 (sum accumulator)
    xorpd %xmm0, %xmm0
    
    # Check if n <= 0
    testq %rdi, %rdi
    jle .L_return
    
    # If n < 4, skip to scalar loop
    cmpq $4, %rdi
    jl .L_scalar_loop
    
    # Initialize ymm1 = 0 (AVX2 accumulator)
    vpxor %ymm1, %ymm1, %ymm1
    
    # Calculate number of 4-element chunks
    movq %rdi, %rax
    shrq $2, %rax
    
    # Index counter
    xorq %rcx, %rcx
    
.L_avx_loop:
    # Load 4 doubles from x[rcx*8]
    vmovupd (%rsi, %rcx, 8), %ymm2
    
    # Square each element
    vmulpd %ymm2, %ymm2, %ymm2
    
    # Add to accumulator
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Move to next 4 elements
    addq $4, %rcx
    decq %rax
    jnz .L_avx_loop
    
    # Horizontal sum of the 4 elements in ymm1
    # Extract high 128 bits
    vextractf128 $1, %ymm1, %xmm2
    
    # Add high 128 bits to low 128 bits
    addpd %xmm2, %xmm1
    
    # Shuffle to get [second, first] from [first, second]
    movapd %xmm1, %xmm2
    shufpd $0x01, %xmm1, %xmm2
    
    # Add the shuffled value: (a+c) + (b+d)
    addsd %xmm2, %xmm1
    
    # Move result to xmm0
    movsd %xmm1, %xmm0
    
.L_scalar_loop:
    # Handle remaining 0-3 elements
    movq %rdi, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L_sqrt
    
    # Calculate starting index for remaining elements
    movq %rdi, %rcx
    subq %rax, %rcx
    
.L_scalar_loop_iter:
    # Load one double from x[rcx*8]
    movsd (%rsi, %rcx, 8), %xmm1
    
    # Square it
    mulsd %xmm1, %xmm1
    
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    # Move to next element
    addq $1, %rcx
    decq %rax
    jnz .L_scalar_loop_iter
    
.L_sqrt:
    # Take square root
    sqrtsd %xmm0, %xmm0
    
.L_return:
    ret
