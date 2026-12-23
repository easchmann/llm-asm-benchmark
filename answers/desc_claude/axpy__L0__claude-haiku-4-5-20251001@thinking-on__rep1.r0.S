.globl axpy

axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)
    
    # Broadcast a to all 4 64-bit elements in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of 4-element blocks
    mov %rdi, %rcx
    shr $2, %rcx                # rcx = n / 4
    xor %rax, %rax              # i = 0 (loop counter)
    
    # Process 4 elements at a time
    test %rcx, %rcx
    jz .scalar_only
    
.vec_loop:
    # Load 4 x values and 4 y values
    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    
    # Compute y = a*x + y
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Store result
    vmovupd %ymm1, (%rdx, %rax, 8)
    
    add $4, %rax
    dec %rcx
    jnz .vec_loop
    
.scalar_only:
    # Process remaining 0-3 elements one at a time
    mov %rdi, %rcx
    and $3, %rcx                # rcx = n % 4
    test %rcx, %rcx
    jz .done
    
.scalar_loop:
    movsd (%rsi, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx, %rax, 8)
    
    inc %rax
    dec %rcx
    jnz .scalar_loop
    
.done:
    ret
