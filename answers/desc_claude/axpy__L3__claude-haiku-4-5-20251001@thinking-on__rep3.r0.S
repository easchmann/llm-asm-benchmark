.globl axpy
axpy:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)
    
    test %rdi, %rdi
    jle .Ldone
    
    # Broadcast a from xmm0 to ymm0 (all 4 positions)
    movsd %xmm0, -8(%rsp)
    vbroadcastsd -8(%rsp), %ymm0
    
    xor %rax, %rax
    
.Lloop_avx2:
    # Calculate remaining elements
    mov %rdi, %rcx
    sub %rax, %rcx
    
    # If less than 4 elements remain, use scalar loop
    cmp $4, %rcx
    jl .Lloop_scalar
    
    # Load 4 elements from x
    vmovupd (%rsi, %rax, 8), %ymm1
    
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Load 4 elements from y
    vmovupd (%rdx, %rax, 8), %ymm2
    
    # Add: y = a*x + y
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Store back to y
    vmovupd %ymm1, (%rdx, %rax, 8)
    
    add $4, %rax
    jmp .Lloop_avx2
    
.Lloop_scalar:
    # Process remaining elements (0-3) one at a time
    cmp %rdi, %rax
    jge .Ldone
    
    # Load x[i]
    movsd (%rsi, %rax, 8), %xmm1
    
    # Multiply by a
    mulsd %xmm0, %xmm1
    
    # Load y[i]
    movsd (%rdx, %rax, 8), %xmm2
    
    # Add
    addsd %xmm2, %xmm1
    
    # Store result to y[i]
    movsd %xmm1, (%rdx, %rax, 8)
    
    inc %rax
    jmp .Lloop_scalar
    
.Ldone:
    ret
