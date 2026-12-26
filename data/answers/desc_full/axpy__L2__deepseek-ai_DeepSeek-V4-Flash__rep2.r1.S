.globl axpy
.text

axpy:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)
    
    # Save a in a non-volatile register (xmm6 is callee-saved)
    vmovapd %xmm0, %xmm6
    
    # Process vectors of 4 doubles using AVX2
    mov %rdi, %rax
    shr $2, %rax               # number of 4-element chunks
    shl $2, %rax               # rax = count of elements processed by vector loop
    mov %rax, %r8              # save for later
    
    test %rax, %rax
    jz .Lscalar                # if no vector chunks, go to scalar
    
    # Broadcast a to all 4 lanes
    vbroadcastsd %xmm6, %ymm0
    
    xor %rcx, %rcx             # vector loop index
.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    add $4, %rcx
    cmp %rax, %rcx
    jl .Lvector_loop
    
    vzeroupper
    
.Lscalar:
    # Process remaining elements (0 to 3)
    mov %r8, %rcx              # start from where vector loop stopped
    cmp %rdi, %rcx
    jge .Ldone
    
.Lscalar_loop:
    movsd (%rsi, %rcx, 8), %xmm0
    movsd (%rdx, %rcx, 8), %xmm1
    mulsd %xmm6, %xmm0         # a * x[i]
    addsd %xmm1, %xmm0         # + y[i]
    movsd %xmm0, (%rdx, %rcx, 8)
    
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop
    
.Ldone:
    ret
