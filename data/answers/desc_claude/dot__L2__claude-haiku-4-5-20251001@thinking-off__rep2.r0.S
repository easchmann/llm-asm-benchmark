.section .text
.globl dot

# double dot(long n, const double *x, const double *y)
# rdi = n (number of elements)
# rsi = x (pointer to x array)
# rdx = y (pointer to y array)
# Return value in xmm0

dot:
    # Handle edge case where n <= 0
    cmp $0, %rdi
    jle .L_zero
    
    # Initialize accumulator to zero
    xorpd %xmm0, %xmm0
    
    # Check if we have at least 4 elements for AVX2 optimization
    cmp $4, %rdi
    jl .L_scalar_loop
    
    # Use AVX2 for processing 4 doubles at a time (256-bit / 64-bit per double)
    xorpd %xmm1, %xmm1        # Secondary accumulator
    xorpd %xmm2, %xmm2        # Third accumulator
    xorpd %xmm3, %xmm3        # Fourth accumulator
    
    mov %rdi, %rax            # rax = n
    shr $2, %rax              # rax = n / 4 (number of 4-element chunks)
    
.L_avx2_loop:
    # Load 4 doubles from x: x[i], x[i+1], x[i+2], x[i+3]
    vmovupd (%rsi), %ymm4
    # Load 4 doubles from y: y[i], y[i+1], y[i+2], y[i+3]
    vmovupd (%rdx), %ymm5
    
    # Multiply and accumulate
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    
    # Move to next 4 elements
    add $32, %rsi
    add $32, %rdx
    
    dec %rax
    jnz .L_avx2_loop
    
    # Handle remaining elements (0 to 3)
    mov %rdi, %rax
    and $3, %rax              # rax = n % 4
    
    # Extract scalar result from ymm0 and continue with scalar loop
    vzeroupper
    
    cmp $0, %rax
    je .L_done
    
.L_scalar_loop:
    # Process remaining elements one at a time
    movsd (%rsi), %xmm1       # Load x[i]
    movsd (%rdx), %xmm2       # Load y[i]
    mulsd %xmm2, %xmm1        # x[i] * y[i]
    addsd %xmm1, %xmm0        # Accumulate
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rax
    jnz .L_scalar_loop
    
.L_done:
    ret
    
.L_zero:
    xorpd %xmm0, %xmm0
    ret
