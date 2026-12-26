.globl axpy
axpy:
    # rdi = n
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)
    
    test %rdi, %rdi
    jle .L_done
    
    xor %r9, %r9     # i = 0 - initialize early before any jumps
    
    # Check if we can use vector code (n >= 4)
    cmp $4, %rdi
    jl .L_scalar_loop
    
    # Broadcast a from xmm0 to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate the boundary for vectorized processing
    mov %rdi, %r8
    and $-4, %r8     # r8 = (n / 4) * 4, rounding down to nearest multiple of 4
    
.L_vector_loop:
    cmp %r8, %r9
    jge .L_scalar_loop
    
    # Load 4 doubles from x[i..i+3]
    vmovupd (%rsi, %r9, 8), %ymm1
    
    # Multiply: a * x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Load 4 doubles from y[i..i+3]
    vmovupd (%rdx, %r9, 8), %ymm2
    
    # Add: (a * x[i..i+3]) + y[i..i+3]
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Store result back to y[i..i+3]
    vmovupd %ymm1, (%rdx, %r9, 8)
    
    # Next 4 elements
    add $4, %r9
    jmp .L_vector_loop
    
.L_scalar_loop:
    # Handle remaining elements (0-3)
    cmp %r9, %rdi
    jle .L_done
    
    # Load x[r9]
    movsd (%rsi, %r9, 8), %xmm1
    
    # Multiply by a
    mulsd %xmm0, %xmm1
    
    # Load y[r9]
    movsd (%rdx, %r9, 8), %xmm2
    
    # Add
    addsd %xmm2, %xmm1
    
    # Store back to y[r9]
    movsd %xmm1, (%rdx, %r9, 8)
    
    # Next element
    inc %r9
    jmp .L_scalar_loop
    
.L_done:
    ret
