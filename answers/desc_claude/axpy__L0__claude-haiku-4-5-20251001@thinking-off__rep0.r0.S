.globl axpy

.text
axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .done
    
    # Broadcast a to all elements of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    xor %r8, %r8        # i = 0
    mov %rdi, %r9       # r9 = n
    
.avx2_loop:
    # Check if we have at least 4 elements left
    mov %r9, %r10
    sub %r8, %r10       # r10 = remaining elements
    cmp $4, %r10
    jl .scalar_loop
    
    # Load 4 elements from x
    vmovupd (%rsi, %r8, 8), %ymm1
    
    # Load 4 elements from y
    vmovupd (%rdx, %r8, 8), %ymm2
    
    # Compute a * x[i]
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Add y[i]
    vaddpd %ymm1, %ymm2, %ymm2
    
    # Store back to y
    vmovupd %ymm2, (%rdx, %r8, 8)
    
    # Next 4 elements
    add $4, %r8
    jmp .avx2_loop
    
.scalar_loop:
    cmp %r8, %r9
    jle .done
    
    # Load x[i]
    movsd (%rsi, %r8, 8), %xmm1
    
    # Load y[i]
    movsd (%rdx, %r8, 8), %xmm2
    
    # Compute a * x[i]
    mulsd %xmm0, %xmm1
    
    # Add y[i]
    addsd %xmm1, %xmm2
    
    # Store back to y[i]
    movsd %xmm2, (%rdx, %r8, 8)
    
    # Next element
    inc %r8
    jmp .scalar_loop
    
.done:
    vzeroupper
    ret
