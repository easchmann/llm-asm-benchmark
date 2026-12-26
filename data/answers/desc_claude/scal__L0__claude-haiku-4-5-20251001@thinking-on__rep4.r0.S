.globl scal
scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long, number of elements)
    # xmm0 = a (double, scalar)
    # rsi = x (double*, pointer to array)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .done
    
    # Broadcast scalar a to all 4 double-precision elements in ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Calculate number of complete 4-element chunks
    mov %rdi, %r8
    shr $2, %r8          # r8 = n / 4
    
    # Calculate number of remaining elements (0-3)
    mov %rdi, %r9
    and $3, %r9          # r9 = n % 4
    
    # rcx is the element index
    xor %rcx, %rcx
    
    # Skip vector processing if n < 4
    test %r8, %r8
    jz .scalar_remainder
    
.vector_loop:
    # Load 4 doubles from x[rcx], x[rcx+1], x[rcx+2], x[rcx+3]
    vmovupd (%rsi, %rcx, 8), %ymm2
    
    # Multiply each double by the scalar
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store results back to array
    vmovupd %ymm2, (%rsi, %rcx, 8)
    
    # Advance to next 4 elements
    add $4, %rcx
    
    # Decrement chunk counter
    dec %r8
    jnz .vector_loop
    
.scalar_remainder:
    # Process remaining 0-3 elements one at a time
    test %r9, %r9
    jz .done
    
.scalar_loop:
    # Load single double from x[rcx]
    movsd (%rsi, %rcx, 8), %xmm2
    
    # Multiply by scalar
    mulsd %xmm0, %xmm2
    
    # Store result back to x[rcx]
    movsd %xmm2, (%rsi, %rcx, 8)
    
    # Advance to next element
    inc %rcx
    
    # Decrement remaining element counter
    dec %r9
    jnz .scalar_loop
    
.done:
    ret
