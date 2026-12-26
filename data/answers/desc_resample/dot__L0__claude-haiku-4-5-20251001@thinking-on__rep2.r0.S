.globl dot
.type dot, @function
dot:
    xorpd %xmm0, %xmm0      # result = 0.0
    
    test %rdi, %rdi         # if n <= 0
    jle .L_done
    
    mov %rdi, %rax          # rax = n
    
    cmp $4, %rdi            # if n < 4
    jl .L_scalar_loop
    
    # Vectorized loop for n >= 4
    vxorpd %ymm1, %ymm1, %ymm1  # accumulator = 0.0
    
    shr $2, %rax            # rax = n / 4
    
.L_vector_loop:
    vmovupd (%rsi), %ymm2   # load 4 x values
    vmovupd (%rdx), %ymm3   # load 4 y values
    
    vmulpd %ymm2, %ymm3, %ymm2  # multiply element-wise
    vaddpd %ymm2, %ymm1, %ymm1  # accumulate
    
    add $32, %rsi           # advance x by 4 doubles
    add $32, %rdx           # advance y by 4 doubles
    
    dec %rax
    jnz .L_vector_loop
    
    # Horizontal sum: ymm1 contains [a, b, c, d]
    vextractf128 $1, %ymm1, %xmm2  # xmm2 = [c, d]
    vaddpd %xmm2, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
    
    addsd %xmm1, %xmm0     # xmm0 += a+c
    psrldq $8, %xmm1       # shift right by 8 bytes
    addsd %xmm1, %xmm0     # xmm0 += b+d
    
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax           # rax = n % 4
    test %rax, %rax
    jz .L_done
    
.L_scalar_loop:
    movsd (%rsi), %xmm1    # load x[i]
    movsd (%rdx), %xmm2    # load y[i]
    
    mulsd %xmm2, %xmm1     # multiply
    addsd %xmm1, %xmm0     # accumulate
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rax
    jnz .L_scalar_loop
    
.L_done:
    ret
