.globl scal
.type scal, @function
scal:
    # Arguments: rdi = n, xmm0 = a, rdx = x
    
    testq %rdi, %rdi
    jle .Ldone
    
    # Broadcast a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    xorq %rcx, %rcx         # i = 0
    movq %rdi, %rax
    subq $4, %rax           # rax = n - 4 (threshold for vectorized loop)
    
.Lavx_loop:
    cmpq %rcx, %rax
    jl .Lscalar_loop
    
    # Process 4 doubles at a time
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    addq $4, %rcx
    jmp .Lavx_loop
    
.Lscalar_loop:
    cmpq %rcx, %rdi
    jle .Ldone
    
    # Process remaining elements one at a time
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx, %rcx, 8)
    
    incq %rcx
    jmp .Lscalar_loop
    
.Ldone:
    ret
