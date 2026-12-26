.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double)
    # rsi = x (pointer to array of doubles)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle done_no_cleanup
    
    # Move scalar from xmm0 to rax for vbroadcastsd
    movq %xmm0, %rax
    
    # Broadcast to AVX2 register (all 4 slots in ymm1)
    vbroadcastsd %rax, %ymm1
    
    # Create SSE2 version for 2-element chunks (xmm2 = [a, a])
    movapd %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2
    
    # Initialize counter
    xor %rcx, %rcx
    
avx2_loop:
    # Check if we can process 4 more elements
    mov %rdi, %r8
    sub %rcx, %r8
    cmp $4, %r8
    jl try_2
    
    # Load 4 elements
    vmovupd (%rsi, %rcx, 8), %ymm3
    # Multiply by scalar
    vmulpd %ymm1, %ymm3, %ymm3
    # Store back
    vmovupd %ymm3, (%rsi, %rcx, 8)
    
    add $4, %rcx
    jmp avx2_loop
    
try_2:
    # Check remaining elements
    mov %rdi, %r8
    sub %rcx, %r8
    cmp $2, %r8
    jl scalar_loop
    
sse2_loop:
    # Check if we can process 2 more elements
    mov %rdi, %r8
    sub %rcx, %r8
    cmp $2, %r8
    jl scalar_loop
    
    # Load 2 elements
    movupd (%rsi, %rcx, 8), %xmm3
    # Multiply by scalar
    mulpd %xmm2, %xmm3
    # Store back
    movupd %xmm3, (%rsi, %rcx, 8)
    
    add $2, %rcx
    jmp sse2_loop
    
scalar_loop:
    # Process remaining single elements
    cmp %rcx, %rdi
    jle done_no_cleanup
    
    # Load 1 element
    movsd (%rsi, %rcx, 8), %xmm3
    # Multiply by original scalar
    mulsd %xmm0, %xmm3
    # Store back
    movsd %xmm3, (%rsi, %rcx, 8)
    
    inc %rcx
    jmp scalar_loop
    
done_no_cleanup:
    ret
