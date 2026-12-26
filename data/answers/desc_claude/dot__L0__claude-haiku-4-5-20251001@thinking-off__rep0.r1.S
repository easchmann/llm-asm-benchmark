.globl dot
.section .text
dot:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Result: xmm0 (double)

    # Initialize accumulators to 0.0
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 (for 4 doubles)
    
    # Check if n <= 0 (shouldn't happen per spec, but be safe)
    cmp $0, %rdi
    jle .L_done
    
    # Use AVX2 for vectorized computation with 4 doubles per iteration
    mov %rdi, %rax               # rax = n
    shr $2, %rax                 # rax = n / 4 (number of 4-element iterations)
    
    cmp $0, %rax
    je .L_scalar_remainder
    
    xor %rcx, %rcx               # rcx = loop counter (iteration number)
    
.L_avx_loop:
    # Load 4 doubles from x at offset rcx*4*8 = rcx*32
    vmovupd (%rsi,%rcx,8), %ymm1
    # Load 4 doubles from y at offset rcx*4*8 = rcx*32
    vmovupd (%rdx,%rcx,8), %ymm2
    
    # Multiply and accumulate
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2
    
    add $4, %rcx                 # rcx += 4 (next 4 elements)
    cmp %rax, %rcx
    jl .L_avx_loop
    
    # Reduce ymm0 to a single double in xmm0
    # ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [c, d]
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0 = [a+c+b+d, ...]
    
    vzeroupper
    
.L_scalar_remainder:
    # Handle remaining elements (0-3)
    # rcx currently holds n/4 * 4, which is the number of elements already processed
    and $3, %rdi                 # rdi = n % 4 (number of remaining elements)
    jz .L_done
    
    # rcx is already set to the starting index for remainder
    
.L_scalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    cmp %rdi, %rcx
    jl .L_scalar_loop
    
.L_done:
    ret
