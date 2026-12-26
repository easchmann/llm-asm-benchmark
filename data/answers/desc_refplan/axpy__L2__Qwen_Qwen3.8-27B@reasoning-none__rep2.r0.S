    .globl axpy
    .type  axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Save nothing (all caller-saved)
    
    # Broadcast a to ymm0
    vmovddup   ymm0, xmm0
    
    # Compute n rounded down to multiple of 4
    # rax = n & ~3
    mov        rax, rdi
    and        rax, -4
    # rcx = index counter for vector loop
    xor        rcx, rcx
    
    # Vector loop: process 4 doubles at a time
    test       rax, rax
    jz         .Lscalar_start
    
.Lvector_loop:
    # Address of x[i] = rsi + 8*rcx
    # Address of y[i] = rdx + 8*rcx
    lea        r8, [rsi + rcx*8]
    lea        r9, [rdx + rcx*8]
    
    # Load x[i..i+3]
    vmovupd    ymm1, [r8]
    # Multiply by a
    vmulpd     ymm1, ymm1, ymm0
    # Load y[i..i+3]
    vmovupd    ymm2, [r9]
    # Add
    vaddpd     ymm1, ymm1, ymm2
    # Store to y[i..i+3]
    vmovupd    [r9], ymm1
    
    add        rcx, 4
    cmp        rcx, rax
    jl         .Lvector_loop
    
.Lscalar_start:
    # Scalar loop: handle remaining n - (n & ~3) elements
    # rcx is now at n & ~3, we need to go until rdi (n)
    test       rax, rax
    # Actually, let's just use a simple loop from current rcx to rdi
    # But we need to be careful: if n < 4, rax = 0 and rcx = 0, so we start from 0
    
    # Compare rcx with rdi
    cmp        rcx, rdi
    je         .Ldone
    
.Lscalar_loop:
    lea        r8, [rsi + rcx*8]
    lea        r9, [rdx + rcx*8]
    
    movsd      xmm1, [r8]
    mulsd      xmm1, xmm0
    movsd      xmm2, [r9]
    addsd      xmm1, xmm2
    movsd      [r9], xmm1
    
    add        rcx, 1
    cmp        rcx, rdi
    jl         .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret
    
    .size  axpy, .-axpy
