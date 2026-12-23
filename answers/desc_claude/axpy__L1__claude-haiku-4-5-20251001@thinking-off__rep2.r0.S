.globl axpy

axpy:
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .axpy_done
    
    # Use AVX2 for vectorized computation when possible
    # Process 4 doubles at a time (256-bit / 64-bit = 4 elements)
    
    # Broadcast scalar 'a' to all lanes
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize loop counter
    xor %rax, %rax          # rax = i = 0
    
    # Calculate how many iterations we can do with 4 elements at a time
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4 (number of 4-element iterations)
    
    # Process 4 elements per iteration using AVX2
    test %rcx, %rcx
    jz .axpy_remainder
    
.axpy_loop_avx2:
    # Load 4 elements from x
    vmovupd (%rsi, %rax, 8), %ymm1
    
    # Load 4 elements from y
    vmovupd (%rdx, %rax, 8), %ymm2
    
    # Compute a * x[i]
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Add y[i]
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Store result back to y
    vmovupd %ymm1, (%rdx, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    
    dec %rcx
    jnz .axpy_loop_avx2
    
.axpy_remainder:
    # Handle remaining elements (0 to 3)
    mov %rdi, %rcx
    and $3, %rcx            # rcx = n % 4 (remaining elements)
    test %rcx, %rcx
    jz .axpy_done
    
    # Convert scalar a back to xmm0 for remaining elements
    # xmm0 already contains the scalar 'a'
    
.axpy_loop_scalar:
    # Load x[i]
    movsd (%rsi, %rax, 8), %xmm1
    
    # Load y[i]
    movsd (%rdx, %rax, 8), %xmm2
    
    # Compute a * x[i]
    mulsd %xmm0, %xmm1
    
    # Add y[i]
    addsd %xmm2, %xmm1
    
    # Store result back to y
    movsd %xmm1, (%rdx, %rax, 8)
    
    # Move to next element
    inc %rax
    
    dec %rcx
    jnz .axpy_loop_scalar
    
.axpy_done:
    # Clear upper bits of ymm0 to avoid potential issues
    vzeroupper
    ret
