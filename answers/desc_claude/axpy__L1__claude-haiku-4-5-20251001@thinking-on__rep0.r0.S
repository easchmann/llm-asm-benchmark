.globl axpy

axpy:
    # Compute y[i] = a*x[i] + y[i] for i in 0..n-1
    # Arguments: rdi=n, xmm0=a, rsi=x, rdx=y
    
    cmp $0, %rdi
    jle .Ldone
    
    # Broadcast 'a' to all 4 positions in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of 4-element chunks
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Lremaining
    
    # Process 4 elements at a time
.Lvector_loop:
    vmovupd (%rsi), %ymm1        # Load 4 x values
    vmovupd (%rdx), %ymm2        # Load 4 y values
    vmulpd %ymm0, %ymm1, %ymm1   # Compute a*x
    vaddpd %ymm1, %ymm2, %ymm1   # Compute a*x+y
    vmovupd %ymm1, (%rdx)        # Store result
    
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .Lvector_loop
    
    # Process remaining 0-3 elements
.Lremaining:
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Ldone
    
.Lscalar_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx)
    
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_loop
    
.Ldone:
    ret
