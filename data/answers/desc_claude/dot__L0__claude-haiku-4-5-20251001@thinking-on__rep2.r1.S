.text
.globl dot
.type dot, @function

dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to first array of doubles)
    # rdx = y (pointer to second array of doubles)
    # Return result in xmm0
    
    test %rdi, %rdi
    jle .return_zero
    
    # Use AVX2 if n >= 4
    cmp $4, %rdi
    jl .scalar_path
    
    # AVX2 path: process 4 doubles per iteration
    vpxor %ymm0, %ymm0, %ymm0      # Initialize accumulator to 0
    
    mov %rdi, %rax
    shr $2, %rax                     # rax = n / 4
    shl $2, %rax                     # rax = (n/4)*4
    xor %rcx, %rcx                   # rcx = element index
    
.avx2_loop:
    cmp %rcx, %rax
    je .avx2_sum
    
    # Load 4 doubles from x and y
    vmovupd (%rsi, %rcx, 8), %ymm1   # Load x[rcx..rcx+3]
    vmovupd (%rdx, %rcx, 8), %ymm2   # Load y[rcx..rcx+3]
    
    # Multiply and accumulate
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rcx
    jmp .avx2_loop
    
.avx2_sum:
    # Reduce 4 doubles in ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # Extract upper 128 bits to xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # Add upper and lower halves
    
    # Now xmm0 = [sum_high, sum_low]
    # We need to add these two 64-bit values
    pshufd $0x4e, %xmm0, %xmm1      # Swap 64-bit halves to xmm1
    addsd %xmm1, %xmm0               # Add: xmm0[63:0] += xmm1[63:0]
    
    vzeroupper                        # Clear upper 128 bits of ymm0
    
    # Process remaining elements (0-3)
    mov %rdi, %rcx
    and $~3, %rcx                    # rcx = (n/4)*4, start index for remainder
    
.remainder_loop:
    cmp %rcx, %rdi
    je .done
    
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .remainder_loop
    
.scalar_path:
    xorpd %xmm0, %xmm0               # Initialize result to 0.0
    xor %rcx, %rcx                   # loop counter
    
.scalar_loop:
    cmp %rcx, %rdi
    je .done
    
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .scalar_loop
    
.return_zero:
    xorpd %xmm0, %xmm0
    
.done:
    ret
