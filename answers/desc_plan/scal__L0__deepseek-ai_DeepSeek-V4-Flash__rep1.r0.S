.globl scal
.type scal, @function
scal:
    pushq %rbx
    pushq %r12
    
    # Save original n and x
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = x (original base)
    
    # If n < 4, skip AVX loop
    cmpq $4, %rdi
    jl .Lscalar_path
    
    # Broadcast a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Compute loop_count = n / 4 (integer division)
    movq %rdi, %rcx
    shrq $2, %rcx            # rcx = n/4
    # Save loop_count in rdx (will use rdx as pointer later)
    movq %rcx, %rdx          # rdx = loop_count
    
    # Initialize pointer to x
    movq %r12, %r8           # r8 = current pointer
    
.Lavx_loop:
    testq %rdx, %rdx
    jz .Lavx_done
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq $32, %r8
    decq %rdx
    jnz .Lavx_loop
    
.Lavx_done:
    # Compute remainder = n % 4
    movq %rbx, %rcx
    andq $3, %rcx            # rcx = remainder (0-3)
    
    # If remainder >= 2, handle 2 at a time with SSE
    cmpq $2, %rcx
    jl .Lhandle_one
    
    # Process 2 doubles
    vmovupd (%r8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r8)
    addq $16, %r8
    subq $2, %rcx
    
.Lhandle_one:
    # If remainder == 1
    testq %rcx, %rcx
    jz .Ldone
    vmovsd (%r8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    jmp .Ldone
    
.Lscalar_path:
    # n < 4, just scalar loop
    movq %rbx, %rcx          # rcx = n
    movq %r12, %r8           # r8 = x
.Lscalar_loop:
    testq %rcx, %rcx
    jz .Ldone
    vmovsd (%r8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    addq $8, %r8
    decq %rcx
    jnz .Lscalar_loop
    
.Ldone:
    popq %r12
    popq %rbx
    ret
.size scal, .-scal
