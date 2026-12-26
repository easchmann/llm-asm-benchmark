.globl dot
dot:
    # rdi = n
    # rsi = x (pointer to doubles)
    # rdx = y (pointer to doubles)
    # Return value in xmm0
    
    # For small n, use scalar loop
    cmp $4, %rdi
    jl .L_scalar_path
    
    # Initialize vector accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    
    mov %rdi, %rax
    shr $3, %rax                # rax = n / 8 (process 8 doubles per iteration)
    
    test %rax, %rax
    jz .L_process_remainder
    
.L_vector_loop:
    # First 4 doubles
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    # Next 4 doubles
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    
    add $64, %rsi
    add $64, %rdx
    
    dec %rax
    jnz .L_vector_loop
    
    # Combine the two accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    
.L_process_remainder:
    mov %rdi, %rax
    and $7, %rax                # rax = n % 8
    jz .L_horizontal_sum
    
    # Try to process 4 more elements
    cmp $4, %rax
    jl .L_scalar_remainder
    
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    add $32, %rsi
    add $32, %rdx
    sub $4, %rax
    
.L_scalar_remainder:
    test %rax, %rax
    jz .L_horizontal_sum
    
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rax
    jnz .L_scalar_remainder
    
.L_horizontal_sum:
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    
    # Shuffle and add to get sum in xmm0[0]
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm0
    addpd %xmm1, %xmm0
    
    ret
    
.L_scalar_path:
    # Scalar loop for n < 4
    xorpd %xmm0, %xmm0
    
.L_scalar_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rdi
    jnz .L_scalar_loop
    
    ret
