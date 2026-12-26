    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y
    
    # Handle the scalar portion first (remainder when n % 4 != 0)
    mov     %rdi, %r8          # copy n
    and     $3, %r8d          # r8 = n % 4 (lower 2 bits)
    test    %r8, %r8
    jz      .vector_loop_start
    
    # Process the first (n % 4) elements with scalar code
    xor     %ecx, %ecx         # loop index
.scalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1   # load x[i]
    movsd   (%rdx,%rcx,8), %xmm2   # load y[i]
    mulsd   %xmm0, %xmm1           # x[i] * a
    addsd   %xmm1, %xmm2           # y[i] + x[i]*a
    movsd   %xmm2, (%rdx,%rcx,8)   # store back to y[i]
    inc     %rcx
    cmp     %r8, %rcx
    jl      .scalar_loop
    
    # Update pointers for vector part (advance by the actual number of elements processed)
    lea     (%rsi,%rcx,8), %rsi   # advance x by 8*rcx bytes
    lea     (%rdx,%rcx,8), %rdx   # advance y similarly
    sub     %r8, %rdi             # remaining n

.vector_loop_start:
    # Check if we have at least 4 elements to process with AVX2
    cmp     $4, %rdi
    jl      .done
    
    # Vector loop processing 4 doubles at a time
    vbroadcastsd  %xmm0, %ymm0    # broadcast a into all 4 lanes
    
.vector_loop:
    # Load 4 x values
    vmovupd (%rsi), %ymm1
    # Load 4 y values
    vmovupd (%rdx), %ymm2
    # Compute x*a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Add to y
    vaddpd  %ymm1, %ymm2, %ymm2
    # Store back to y
    vmovupd %ymm2, (%rdx)
    
    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    
    # Check if we have at least 4 more
    cmp     $4, %rdi
    jge     .vector_loop
    
    # Handle remaining 1-3 elements with scalar
    vzeroupper                     # clear upper parts of YMM registers
    test    %rdi, %rdi
    jz      .done
    
.scalar_remainder:
    xor     %ecx, %ecx
.scalar_rem_loop:
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .scalar_rem_loop
    
.done:
    ret
    .size axpy, .-axpy
