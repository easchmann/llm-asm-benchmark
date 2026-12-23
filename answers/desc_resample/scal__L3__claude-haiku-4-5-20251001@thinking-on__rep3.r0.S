.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    # Exit early if n <= 0
    test %rdi, %rdi
    jle .Ldone
    
    # Broadcast a to all 4 lanes of ymm0: ymm0 = [a, a, a, a]
    vbroadcastsd %xmm0, %ymm0
    
    xor %rcx, %rcx  # rcx = loop counter (index)
    
.Lloop_vec4:
    # Check if at least 4 elements remain
    lea 4(%rcx), %rax
    cmp %rax, %rdi
    jl .Lloop_scalar
    
    # Load 4 doubles: ymm1 = [x[rcx], x[rcx+1], x[rcx+2], x[rcx+3]]
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    # Multiply by a: ymm1 = ymm1 * ymm0
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store back
    vmovupd %ymm1, (%rsi, %rcx, 8)
    
    # Next group of 4
    add $4, %rcx
    jmp .Lloop_vec4
    
.Lloop_scalar:
    # Process remaining elements (less than 4)
    cmp %rcx, %rdi
    jle .Ldone
    
    # Load one double
    movsd (%rsi, %rcx, 8), %xmm1
    
    # Multiply
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi, %rcx, 8)
    
    # Next element
    inc %rcx
    jmp .Lloop_scalar
    
.Ldone:
    ret
