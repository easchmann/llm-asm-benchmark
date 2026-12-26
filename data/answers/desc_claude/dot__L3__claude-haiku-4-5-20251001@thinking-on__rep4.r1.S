.text
.globl dot
.type dot, @function
dot:
    # rdi = n
    # rsi = x (pointer to doubles)
    # rdx = y (pointer to doubles)
    
    # Check if n <= 0
    test %rdi, %rdi
    jz .Ldot_return_zero
    
    # Initialize scalar accumulator
    xorpd %xmm0, %xmm0
    
    # Check if n < 8
    cmp $8, %rdi
    jl .Ldot_scalar_loop
    
    # Use AVX2 for vectorized processing
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    
    # Calculate number of 8-element groups
    mov %rdi, %rax
    shr $3, %rax            # rax = n / 8
    
.Ldot_avx_loop:
    # Load and multiply first 4 doubles
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    # Load and multiply next 4 doubles
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    
    add $64, %rsi
    add $64, %rdx
    dec %rax
    jnz .Ldot_avx_loop
    
    # Combine the two 256-bit accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Horizontal sum within 256-bit register
    vhaddpd %ymm0, %ymm0, %ymm0
    # ymm0 = [a+b, c+d, a+b, c+d]
    
    # Extract upper 128 bits and complete the sum
    vextractf128 $1, %ymm0, %xmm1
    vhaddpd %xmm1, %xmm0, %xmm0
    # xmm0 = [final_sum, ...]
    
    # Handle remainder elements (n % 8)
    and $7, %rdi
    jz .Ldot_done
    
.Ldot_scalar_loop:
    # Load elements and accumulate
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Ldot_scalar_loop
    
.Ldot_done:
    ret
    
.Ldot_return_zero:
    xorpd %xmm0, %xmm0
    ret
