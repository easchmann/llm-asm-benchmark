.globl axpy

axpy:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to input array)
    # rdx = y (pointer to input/output array)
    
    # Broadcast scalar 'a' to all 4 positions in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Check if we have at least 4 elements for vector processing
    cmp $4, %rdi
    jl .scalar_loop
    
.vector_loop:
    # Load 4 x values (32 bytes = 4 doubles)
    vmovupd (%rsi), %ymm1
    
    # Load 4 y values
    vmovupd (%rdx), %ymm2
    
    # Compute: ymm1 = a * x
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Compute: ymm2 = a*x + y
    vaddpd %ymm1, %ymm2, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rdx)
    
    # Move to next 4 elements
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    
    # Check if we have at least 4 more elements
    cmp $4, %rdi
    jge .vector_loop
    
.scalar_loop:
    # Process remaining 0-3 elements
    test %rdi, %rdi
    jz .done
    
    # Load single x value
    movsd (%rsi), %xmm1
    
    # Load single y value
    movsd (%rdx), %xmm2
    
    # Compute: xmm1 = a * x
    mulsd %xmm0, %xmm1
    
    # Compute: xmm2 = a*x + y
    addsd %xmm1, %xmm2
    
    # Store result back to y
    movsd %xmm2, (%rdx)
    
    # Move to next element
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    
    jmp .scalar_loop
    
.done:
    ret
