.text
.globl dot
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # Returns in xmm0 (double)
    
    test %rdi, %rdi
    jle .zero_result
    
    # Initialize accumulators
    vpxor %ymm0, %ymm0, %ymm0  # ymm0 accumulator
    vpxor %ymm1, %ymm1, %ymm1  # ymm1 accumulator
    
    xor %rax, %rax      # index = 0
    mov %rdi, %rcx      # count = n
    shr $3, %rcx        # count = n / 8
    
    test %rcx, %rcx
    jz .scalar_all
    
.avx2_loop:
    # Load and multiply first 4 elements
    vmovupd (%rsi, %rax, 8), %ymm2    # ymm2 = x[i:i+4]
    vmovupd (%rdx, %rax, 8), %ymm3    # ymm3 = y[i:i+4]
    vmulpd %ymm3, %ymm2, %ymm2        # ymm2 = x[i:i+4] * y[i:i+4]
    vaddpd %ymm2, %ymm0, %ymm0        # ymm0 += ymm2
    
    # Load and multiply next 4 elements
    vmovupd 32(%rsi, %rax, 8), %ymm2   # ymm2 = x[i+4:i+8]
    vmovupd 32(%rdx, %rax, 8), %ymm3   # ymm3 = y[i+4:i+8]
    vmulpd %ymm3, %ymm2, %ymm2        # ymm2 = x[i+4:i+8] * y[i+4:i+8]
    vaddpd %ymm2, %ymm1, %ymm1        # ymm1 += ymm2
    
    add $8, %rax        # index += 8
    dec %rcx
    jnz .avx2_loop
    
    # Combine accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    
.scalar_all:
    # Handle remaining elements (up to 7)
    mov %rdi, %rcx
    and $7, %rcx        # count = n % 8
    test %rcx, %rcx
    jz .reduce
    
.scalar_loop:
    vmovsd (%rsi, %rax, 8), %xmm1  # xmm1 = x[i]
    vmulsd (%rdx, %rax, 8), %xmm1, %xmm1  # xmm1 *= y[i]
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0 += xmm1
    
    inc %rax
    dec %rcx
    jnz .scalar_loop
    
.reduce:
    # Reduce ymm0 to a single double in xmm0
    # ymm0 = [a, b, c, d]
    vperm2f128 $0x21, %ymm0, %ymm0, %ymm1  # ymm1 = [c, d, a, b]
    vaddpd %ymm1, %ymm0, %ymm0             # ymm0[0:127] = [a+c, b+d]
    
    # Sum the two remaining elements: (a+c) + (b+d)
    vpermilpd $1, %xmm0, %xmm1  # xmm1 = [b+d, a+c]
    vaddsd %xmm1, %xmm0, %xmm0  # xmm0 = (a+c) + (b+d)
    
    ret
    
.zero_result:
    xorpd %xmm0, %xmm0
    ret
