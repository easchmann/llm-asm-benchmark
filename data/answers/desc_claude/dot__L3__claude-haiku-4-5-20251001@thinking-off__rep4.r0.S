.globl dot
.type dot, @function
dot:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # rdx = y (pointer to double array)
    
    # Return value in xmm0
    
    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0        # xmm0 = 0.0 (for scalar result)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .L_done
    
    # Use AVX2 to process 4 doubles at a time if n >= 4
    cmp $4, %rdi
    jl .L_scalar_loop
    
    # Initialize AVX2 accumulators (4 doubles each)
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = [0.0, 0.0, 0.0, 0.0]
    vxorpd %ymm1, %ymm1, %ymm1   # ymm1 = [0.0, 0.0, 0.0, 0.0]
    
    # Calculate how many complete 8-element blocks we can process
    mov %rdi, %rax
    shr $3, %rax               # rax = n / 8
    test %rax, %rax
    jz .L_process_remainder
    
.L_avx2_loop_8:
    # Load 4 doubles from x and y
    vmovupd 0(%rsi), %ymm2     # ymm2 = x[0:4]
    vmovupd 0(%rdx), %ymm3     # ymm3 = y[0:4]
    vmulpd %ymm2, %ymm3, %ymm2 # ymm2 = x[0:4] * y[0:4]
    vaddpd %ymm2, %ymm0, %ymm0 # ymm0 += ymm2
    
    # Load next 4 doubles
    vmovupd 32(%rsi), %ymm2    # ymm2 = x[4:8]
    vmovupd 32(%rdx), %ymm3    # ymm3 = y[4:8]
    vmulpd %ymm2, %ymm3, %ymm2 # ymm2 = x[4:8] * y[4:8]
    vaddpd %ymm2, %ymm1, %ymm1 # ymm1 += ymm2
    
    # Advance pointers
    add $64, %rsi              # x += 8 doubles (64 bytes)
    add $64, %rdx              # y += 8 doubles (64 bytes)
    
    dec %rax
    jnz .L_avx2_loop_8
    
    # Combine ymm0 and ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Horizontal sum of ymm0: sum all 4 doubles
    vhaddpd %ymm0, %ymm0, %ymm0 # ymm0[0:1] = sum of first 2, ymm0[2:3] = sum of last 2
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0  # xmm0[0] = total sum
    
.L_process_remainder:
    # Process remaining elements
    mov %rdi, %rax
    and $7, %rax               # rax = n % 8
    test %rax, %rax
    jz .L_done
    
.L_scalar_loop:
    # Process remaining elements one at a time
    movsd 0(%rsi), %xmm1       # xmm1 = *x
    movsd 0(%rdx), %xmm2       # xmm2 = *y
    mulsd %xmm2, %xmm1         # xmm1 *= *y
    addsd %xmm1, %xmm0         # accumulate
    
    add $8, %rsi               # x++
    add $8, %rdx               # y++
    
    dec %rax
    jnz .L_scalar_loop
    
.L_done:
    # Result is in xmm0
    ret
