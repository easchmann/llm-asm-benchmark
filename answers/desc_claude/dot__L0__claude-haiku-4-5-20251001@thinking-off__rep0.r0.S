.globl dot
.section .text
dot:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Result: xmm0 (double)

    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0        # xmm0 = 0.0
    
    # Check if n <= 0 (shouldn't happen per spec, but be safe)
    cmp $0, %rdi
    jle .L_done
    
    # Use AVX2 for vectorized computation with 4 doubles per iteration
    # Each double is 8 bytes, so we process 4 at a time (32 bytes)
    mov %rdi, %rax            # rax = n
    shr $2, %rax              # rax = n / 4 (number of 4-element iterations)
    
    xorpd %xmm0, %xmm0        # xmm0 = accumulator for dot product
    xorpd %xmm1, %xmm1        # xmm1 = second accumulator (for pipelining)
    xorpd %xmm2, %xmm2        # xmm2 = third accumulator
    xorpd %xmm3, %xmm3        # xmm3 = fourth accumulator
    
    cmp $0, %rax
    je .L_scalar_remainder
    
    mov $0, %rcx              # rcx = loop counter
    
.L_avx_loop:
    # Load 4 doubles from x
    vmovupd (%rsi,%rcx,8), %ymm4
    # Load 4 doubles from y
    vmovupd (%rdx,%rcx,8), %ymm5
    
    # Multiply and accumulate
    vmulpd %ymm4, %ymm5, %ymm5
    
    # Add to accumulators in round-robin fashion for better pipeline usage
    vaddpd %ymm5, %ymm0, %ymm0
    
    add $4, %rcx
    cmp %rax, %rcx
    jl .L_avx_loop
    
    # Convert ymm0 to xmm0 and add the high 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vzeroupper
    
.L_scalar_remainder:
    # Handle remaining elements (0-3)
    and $3, %rdi               # rdi = n % 4
    jz .L_done
    
    mov %rcx, %rax             # rax = starting index for remainder
    
.L_scalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    cmp %rdi, %rax
    jl .L_scalar_loop
    
.L_done:
    ret
