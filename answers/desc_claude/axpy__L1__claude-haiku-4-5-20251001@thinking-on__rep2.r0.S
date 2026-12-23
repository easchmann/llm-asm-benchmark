.globl axpy
axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)
    
    test %rdi, %rdi
    jz .done
    
    # Broadcast scalar a to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    xor %r8, %r8
    
.vector_loop:
    # Check if we have at least 4 elements left
    lea (%r8, 4), %r10
    cmp %r10, %rdi
    jl .scalar_loop
    
    # Load 4 elements from x
    vmovupd (%rsi, %r8, 8), %ymm1
    
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Load 4 elements from y
    vmovupd (%rdx, %r8, 8), %ymm2
    
    # Add: y + (a * x)
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Store result back to y
    vmovupd %ymm1, (%rdx, %r8, 8)
    
    # Move to next 4 elements
    add $4, %r8
    jmp .vector_loop
    
.scalar_loop:
    # Process remaining 0-3 elements
    cmp %r8, %rdi
    jge .done
    
    # Load x[i]
    movsd (%rsi, %r8, 8), %xmm1
    
    # Multiply by a
    mulsd %xmm0, %xmm1
    
    # Load y[i]
    movsd (%rdx, %r8, 8), %xmm2
    
    # Add
    addsd %xmm2, %xmm1
    
    # Store y[i]
    movsd %xmm1, (%rdx, %r8, 8)
    
    inc %r8
    jmp .scalar_loop
    
.done:
    vzeroupper
    ret
