    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Function prologue: not needed (no stack usage)
    
    # Broadcast scalar a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Compute n rounded down to multiple of 4 (n & -4)
    movq %rdi, %rax
    andq $-4, %rax          # rax = n & ~3
    
    # Vector loop
    xorl %ecx, %ecx         # i = 0
    cmpq %rax, %rcx
    jge .Lscalar_loop       # if i >= vector_end, skip vector part
    
.Lvector_loop:
    # Load x[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Load y[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2
    # Add to y[i..i+3]
    vaddpd %ymm2, %ymm1, %ymm1
    # Store back to y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)
    
    addq $4, %rcx           # i += 4
    cmpq %rax, %rcx
    jl .Lvector_loop
    
.Lscalar_loop:
    cmpq %rdi, %rcx         # i < n?
    jge .Ldone
    
    # y[i] = y[i] + a * x[i]
    vmovsd (%rsi,%rcx,8), %xmm1   # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1    # a * x[i]
    vmovsd (%rdx,%rcx,8), %xmm2   # load y[i]
    vaddsd %xmm2, %xmm1, %xmm1    # y[i] + a*x[i]
    vmovsd %xmm1, (%rdx,%rcx,8)   # store back
    
    incq %rcx
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
