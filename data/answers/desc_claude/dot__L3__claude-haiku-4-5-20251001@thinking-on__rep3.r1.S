.globl dot
.type dot, @function
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    # return value in xmm0
    
    # Initialize xmm0 to 0
    vxorpd %xmm0, %xmm0, %xmm0
    
    # Check if n >= 4 to use AVX2 path
    cmp $4, %rdi
    jl .remainder_scalar
    
    # Initialize ymm0 to 0 for AVX2 loop
    vxorpd %ymm0, %ymm0, %ymm0
    
.loop_avx2:
    # Load 4 doubles from x into ymm1
    vmovapd (%rsi), %ymm1
    # Load 4 doubles from y into ymm2
    vmovapd (%rdx), %ymm2
    # Multiply and accumulate
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Move to next 4 elements (4 * 8 = 32 bytes)
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    
    # Continue loop if n >= 4
    cmp $4, %rdi
    jge .loop_avx2
    
    # Sum the 4 partial results in ymm0 into xmm0
    # Extract upper 128 bits and add to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # xmm0 now contains 2 partial sums, add them together
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
    # Clear upper 128 bits of YMM registers
    vzeroupper

.remainder_scalar:
    # Check if there are remaining elements (0-3)
    test %rdi, %rdi
    jz .done
    
.loop_remainder:
    # Load one element from each array
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    
    # Multiply and add to accumulator
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Move to next element
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .loop_remainder
    
.done:
    ret
