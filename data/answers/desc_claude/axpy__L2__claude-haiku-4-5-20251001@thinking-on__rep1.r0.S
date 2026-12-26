.globl axpy
.type axpy, @function
axpy:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (long, number of elements)
    #   xmm0 = a (double, scalar multiplier)
    #   rsi = x (const double*, input vector)
    #   rdx = y (double*, output vector)
    # 
    # Computes: y[i] = a * x[i] + y[i] for i = 0..n-1
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .done
    
    # Broadcast scalar a to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize index to 0
    xor %rcx, %rcx
    
    # Calculate number of complete 4-element chunks
    mov %rdi, %rax
    and $-4, %rax  # rax = (n / 4) * 4
    
    # Process 4 elements at a time using AVX2
.vector_loop:
    cmp %rax, %rcx
    jge .scalar_loop
    
    # Load x[i..i+3] and y[i..i+3]
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    # Compute: ymm1 = a * x, ymm2 = a*x + y
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    
    # Store result to y[i..i+3]
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    # Move to next 4 elements
    add $4, %rcx
    jmp .vector_loop
    
    # Process remaining 1-3 elements with scalar operations
.scalar_loop:
    cmp %rdi, %rcx
    jge .done
    
    # Load x[i] and y[i]
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    
    # Compute: xmm1 = a * x, xmm2 = a*x + y
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    
    # Store result to y[i]
    movsd %xmm2, (%rdx, %rcx, 8)
    
    # Move to next element
    inc %rcx
    jmp .scalar_loop
    
.done:
    vzeroupper
    ret
