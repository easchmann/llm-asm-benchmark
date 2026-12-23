.globl dot
.type dot, @function
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0 (double)
    
    xorpd %xmm0, %xmm0      # s = 0.0 (clear xmm0)
    test %rdi, %rdi         # check if n <= 0
    jle .L_end
    
    # Check if we can use AVX2 (4 doubles at a time)
    cmp $4, %rdi
    jl .L_scalar
    
    # Initialize accumulator for 4 parallel sums
    vxorpd %ymm1, %ymm1, %ymm1   # sum1 = 0.0 (4 doubles)
    vxorpd %ymm2, %ymm2, %ymm2   # sum2 = 0.0 (4 doubles)
    
    # Process 8 elements at a time (using two ymm registers)
    mov %rdi, %rax
    shr $3, %rax            # rax = n / 8
    test %rax, %rax
    jz .L_remaining_avx2
    
.L_avx2_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm3   # load x[i..i+3]
    vmovupd (%rdx), %ymm4   # load y[i..i+3]
    vmulpd %ymm3, %ymm4, %ymm3 # x[i..i+3] * y[i..i+3]
    vaddpd %ymm3, %ymm1, %ymm1 # sum1 += products
    
    # Load next 4 doubles
    vmovupd 32(%rsi), %ymm3 # load x[i+4..i+7]
    vmovupd 32(%rdx), %ymm4 # load y[i+4..i+7]
    vmulpd %ymm3, %ymm4, %ymm3 # x[i+4..i+7] * y[i+4..i+7]
    vaddpd %ymm3, %ymm2, %ymm2 # sum2 += products
    
    add $64, %rsi           # x += 8
    add $64, %rdx           # y += 8
    dec %rax
    jnz .L_avx2_loop
    
    # Add the two accumulators
    vaddpd %ymm1, %ymm2, %ymm1
    
    # Horizontal sum of ymm1 (4 doubles -> 1 double)
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vshufpd $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vcvtpd2ps %ymm1, %xmm0
    vcvtps2pd %xmm0, %ymm0
    vextractf128 $0, %ymm0, %xmm0
    
    # Handle remaining elements
    mov %rdi, %rax
    and $7, %rax            # rax = n % 8
    test %rax, %rax
    jz .L_end
    
.L_scalar:
    # Process remaining elements one by one
    xorpd %xmm1, %xmm1     # temp accumulator
    
.L_scalar_loop:
    movsd (%rsi), %xmm2    # load x[i]
    mulsd (%rdx), %xmm2    # x[i] * y[i]
    addsd %xmm2, %xmm1     # sum += product
    
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .L_scalar_loop
    
    addsd %xmm1, %xmm0
    
.L_remaining_avx2:
    mov %rdi, %rax
    and $7, %rax
    test %rax, %rax
    jz .L_end
    
    xorpd %xmm1, %xmm1
.L_remaining_loop:
    movsd (%rsi), %xmm2
    mulsd (%rdx), %xmm2
    addsd %xmm2, %xmm1
    
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .L_remaining_loop
    
    addsd %xmm1, %xmm0
    
.L_end:
    vzeroupper              # clear upper half of ymm registers
    ret
