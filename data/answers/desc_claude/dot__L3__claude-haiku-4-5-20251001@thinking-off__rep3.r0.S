.text
.globl dot

# double dot(long n, const double *x, const double *y)
# rdi = n
# rsi = x
# rdx = y
# return value in xmm0

dot:
    # Handle edge case of n <= 0
    cmp $0, %rdi
    jle .L_zero
    
    # Use AVX2 for vectorized computation
    # Process 4 doubles at a time (256-bit / 64-bit = 4)
    xorpd %xmm0, %xmm0        # accumulator = 0.0
    xor %rax, %rax            # index = 0
    
    # Check if we can do AVX2 processing (4 elements at a time)
    cmp $4, %rdi
    jl .L_scalar_loop_setup
    
.L_avx2_loop:
    # Load 4 doubles from x
    vmovupd (%rsi, %rax, 8), %ymm1
    # Load 4 doubles from y
    vmovupd (%rdx, %rax, 8), %ymm2
    # Multiply
    vmulpd %ymm2, %ymm1, %ymm1
    # Convert ymm result to xmm and add to accumulator
    # We need to sum the 4 elements in ymm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    # Now sum the 2 elements in xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    # Add to accumulator
    vaddpd %xmm1, %xmm0, %xmm0
    
    add $4, %rax
    cmp %rdi, %rax
    jl .L_avx2_loop
    
    # Handle remaining elements
    jmp .L_done
    
.L_scalar_loop_setup:
    xor %rax, %rax
    xorpd %xmm0, %xmm0
    
.L_scalar_loop:
    cmp %rdi, %rax
    jge .L_done
    
    # Load x[i] and y[i]
    movsd (%rsi, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .L_scalar_loop
    
.L_zero:
    xorpd %xmm0, %xmm0
    ret
    
.L_done:
    vzeroupper
    ret
