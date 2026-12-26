.global axpy
.text
.align 16

axpy:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # xmm0 = a (double)
    # rsi = x (pointer to array)
    # rdx = y (pointer to array)
    
    # Handle n <= 0
    cmp $0, %rdi
    jle .done
    
    # Broadcast a to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Use AVX2 for vectorized computation when possible
    # Process 4 doubles at a time (256-bit = 4 * 64-bit)
    
    mov %rdi, %rcx          # rcx = n (loop counter)
    xor %r8, %r8            # r8 = index (in elements)
    
    # Check if we can do 4-element chunks
    cmp $4, %rcx
    jl .scalar_loop
    
.vector_loop_4:
    # Check if we have at least 4 elements left
    mov %rcx, %r9
    sub %r8, %r9            # r9 = remaining elements
    cmp $4, %r9
    jl .scalar_loop
    
    # Load 4 doubles from x: x[i], x[i+1], x[i+2], x[i+3]
    vmovupd (%rsi, %r8, 8), %ymm1
    
    # Load 4 doubles from y: y[i], y[i+1], y[i+2], y[i+3]
    vmovupd (%rdx, %r8, 8), %ymm2
    
    # Compute a * x[i..i+3]
    vmulpd %ymm1, %ymm0, %ymm1
    
    # Add y[i..i+3]
    vaddpd %ymm1, %ymm2, %ymm1
    
    # Store result back to y
    vmovupd %ymm1, (%rdx, %r8, 8)
    
    # Move to next 4 elements
    add $4, %r8
    
    # Check if more 4-element chunks available
    mov %rcx, %r9
    sub %r8, %r9
    cmp $4, %r9
    jge .vector_loop_4
    
.scalar_loop:
    # Process remaining elements one at a time
    cmp %r8, %rcx
    jle .done
    
    # Load x[i]
    movsd (%rsi, %r8, 8), %xmm1
    
    # Load y[i]
    movsd (%rdx, %r8, 8), %xmm2
    
    # Compute a * x[i] (using xmm3 as temporary, don't modify xmm0)
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    
    # Add y[i]
    addsd %xmm2, %xmm3
    
    # Store result to y[i]
    movsd %xmm3, (%rdx, %r8, 8)
    
    # Increment index and continue
    inc %r8
    jmp .scalar_loop
    
.done:
    # Clear upper half of ymm0 to avoid state leakage
    vzeroupper
    ret
