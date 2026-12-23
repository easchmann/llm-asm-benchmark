.globl axpy
.text

axpy:
    # Arguments:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (const double*)
    #   %rdx = y (double*)

    # Broadcast scalar a to all lanes of %ymm1
    vbroadcastsd %xmm0, %ymm1

    # Compute vector count: n / 4
    mov %rdi, %r8
    shr $2, %r8
    je .Lremainder      # if n < 4, skip vector loop

    # Vector loop setup
    xor %rax, %rax      # byte offset = 0
.Lvec_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rdx,%rax), %ymm3
    
    # Compute a*x + y
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm4
    
    # Store result back to y
    vmovupd %ymm4, (%rdx,%rax)
    
    # Increment offset by 32 bytes (4 doubles)
    add $32, %rax
    dec %r8
    jne .Lvec_loop

.Lremainder:
    # Compute remainder count: n % 4
    mov %rdi, %r9
    and $3, %r9
    je .Ldone           # if remainder is 0, we're done

    # Compute pointer to start of remainder elements
    mov %rdi, %r10
    sub %r9, %r10       # r10 = number of vector-processed elements (multiple of 4)
    lea (%rsi,%r10,8), %rsi  # advance x to remainder start
    lea (%rdx,%r10,8), %rdx  # advance y to remainder start

.Lscalar_loop:
    # Load scalar values
    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    
    # Compute a*x + y (scalar)
    mulsd %xmm0, %xmm2      # a * x
    addsd %xmm3, %xmm2      # + y
    
    # Store result
    movsd %xmm2, (%rdx)
    
    # Advance pointers by 8 bytes
    add $8, %rsi
    add $8, %rdx
    
    dec %r9
    jne .Lscalar_loop

.Ldone:
    # Zero upper bits of ymm registers to avoid potential issues
    # (AVX state is caller-saved, but good practice)
    vzeroupper
    ret
