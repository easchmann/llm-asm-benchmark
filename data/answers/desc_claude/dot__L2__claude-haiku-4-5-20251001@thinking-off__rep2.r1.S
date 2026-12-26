.section .text
.globl dot

# double dot(long n, const double *x, const double *y)
# rdi = n (number of elements)
# rsi = x (pointer to x array)
# rdx = y (pointer to y array)
# Return value in xmm0

dot:
    # Initialize accumulators to zero
    xorpd %xmm0, %xmm0        # Main accumulator
    xorpd %xmm1, %xmm1        # Secondary accumulator for AVX2
    xorpd %xmm2, %xmm2        # Third accumulator
    xorpd %xmm3, %xmm3        # Fourth accumulator
    
    # Check if we have at least 4 elements for AVX2 optimization
    cmp $4, %rdi
    jl .L_scalar_loop
    
    mov %rdi, %rax            # rax = n
    shr $2, %rax              # rax = n / 4 (number of 4-element chunks)
    
.L_avx2_loop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm4
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm5
    
    # Multiply
    vmulpd %ymm4, %ymm5, %ymm4
    
    # Accumulate into xmm0/xmm1/xmm2/xmm3
    # Extract low and high 128-bit parts and add to different accumulators
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm4, %xmm0, %xmm0
    vaddpd %xmm5, %xmm1, %xmm1
    
    # Move to next 4 elements
    add $32, %rsi
    add $32, %rdx
    
    dec %rax
    jnz .L_avx2_loop
    
    # Add the two accumulators together
    addpd %xmm1, %xmm0
    
    vzeroupper
    
    # Handle remaining elements (0 to 3)
    mov %rdi, %rax
    and $3, %rax              # rax = n % 4
    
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
