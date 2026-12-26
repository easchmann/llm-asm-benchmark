.section .text
.globl dot

dot:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # rdx = y (pointer to array of doubles)
    #
    # Return value in xmm0 (double)
    
    # Initialize accumulator to 0.0
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Initialize element index counter early
    xor %rcx, %rcx
    
    # Calculate number of complete groups of 4 elements
    mov %rdi, %rax
    shr $2, %rax                # rax = n / 4
    
    # If no complete groups, skip to scalar loop
    test %rax, %rax
    jz .scalar_loop
    
.avx_loop:
    # Load 4 doubles from x array
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    # Load 4 doubles from y array
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    # Fused multiply-add: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    
    # Advance to next group of 4
    add $4, %rcx
    dec %rax
    jnz .avx_loop
    
.scalar_loop:
    # Process remaining elements (0-3)
    and $3, %rdi                # rdi = n % 4
    jz .horizontal_sum
    
    mov %rdi, %rax              # Remaining element count
    
.scalar_iter:
    # Load scalar values
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    dec %rax
    jnz .scalar_iter
    
.horizontal_sum:
    # Sum the 4 lanes of ymm0 to get final result in xmm0
    
    # Extract upper 128 bits of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1
    
    # Add upper and lower 128-bit halves
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Horizontal add to sum the two remaining doubles
    vhaddpd %xmm0, %xmm0, %xmm0
    
    ret
