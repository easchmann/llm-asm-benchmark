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
    
    # Check if n < 4 (use scalar loop for small n)
    cmp $4, %rdi
    jl .Ldot_scalar_only
    
    # Initialize two 256-bit accumulators for vectorized processing
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    
    # Calculate number of 8-element groups
    mov %rdi, %rax
    shr $3, %rax            # rax = n / 8
    test %rax, %rax
    jz .Ldot_final_scalar
    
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
    
    # Horizontal sum: sum all 4 doubles in ymm0
    vhaddpd %ymm0, %ymm0, %ymm0   # [a+b, c+d, a+b, c+d]
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits
    vhaddpd %xmm1, %xmm0, %xmm0    # Final sum in lower 64 bits
    
    # Handle remainder elements (n % 8)
    and $7, %rdi
    jz .Ldot_done
    
    # Fall through to process remaining elements
.Ldot_final_scalar:
    cmp $0, %rdi
    jle .Ldot_done
    jmp .Ldot_scalar_loop
    
.Ldot_scalar_only:
    # Initialize result to 0 for scalar-only path
    xorpd %xmm0, %xmm0
    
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
