    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = out
    
    # Save registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    
    # Initialize sum = 0
    xorl    %eax, %eax              # eax = 0 (accumulator for scalar part)
    
    # Check if n is large enough to use SIMD (process 4 at a time)
    cmpq    $4, %rdi
    jl      .Lscalar_only           # if n < 4, just use scalar
    
    # Process 4 elements at a time with AVX2
    movq    %rdi, %r8               # r8 = n
    xorl    %r9d, %r9d              # r9 = index = 0
    vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = [0,0,0,0] - carry sum
    
.Lvector_loop:
    cmpq    $4, %r8
    jl      .Lvector_tail           # if remaining < 4, go to tail
    
    # Load 4 elements: a[index], a[index+1], a[index+2], a[index+3]
    vmovupd (%rsi,%r9,8), %ymm1     # ymm1 = [a0,a1,a2,a3]
    
    # Add carry sum to all elements
    vpaddq  %ymm0, %ymm1, %ymm2     # ymm2 = [carry+a0, carry+a1, carry+a2, carry+a3]
    
    # Compute prefix sums within the vector:
    # out[0] = carry + a0
    # out[1] = carry + a0 + a1
    # out[2] = carry + a0 + a1 + a2
    # out[3] = carry + a0 + a1 + a2 + a3
    
    # Move prefix sum to result
    vmovupd %ymm2, (%rdx,%r9,8)     # store [carry+a0, carry+a1, carry+a2, carry+a3]
    
    # Wait - this is wrong, we need sequential prefix. Let me redo.
    
    # Restart the vector processing properly
    xorl    %r9d, %r9d              # index = 0
    xorl    %eax, %eax              # sum = 0
    
    # Process 8 elements at a time (two 4-vectors)
    cmpq    $8, %rdi
    jl      .Lprocess_4
    
.Lprocess_8:
    cmpq    $8, %rdi
    jl      .Lprocess_4
    
    # Load first 4 elements
    vmovupd (%rsi), %ymm1           # ymm1 = [a0,a1,a2,a3]
    # Add carry sum
    vpaddq  %ymm0, %ymm1, %ymm2     # ymm2 = [s+a0, s+a1, s+a2, s+a3]
    
    # Compute proper prefix sums
    # First element: s + a0
    vpermq  $0x00, %ymm1, %ymm3     # broadcast a0
    vpaddq  %ymm0, %ymm3, %ymm3     # s+a0
    vmovupd %ymm3, (%rdx)           # out[0] = s+a0
    
    # Second element: s + a0 + a1
    vpermq  $0x55, %ymm1, %ymm4     # broadcast a1
    vpaddq  %ymm3, %ymm4, %ymm4     # s+a0+a1
    vmovupd %ymm4, 8(%rdx)          # out[1] = s+a0+a1
    
    # Third element: s + a0 + a1 + a2
    vpermq  $0xAA, %ymm1, %ymm5     # broadcast a2
    vpaddq  %ymm4, %ymm5, %ymm5     # s+a0+a1+a2
    vmovupd %ymm5, 16(%rdx)         # out[2] = s+a0+a1+a2
    
    # Fourth element: s + a0 + a1 + a2 + a3
    vpermq  $0xFF, %ymm1, %ymm6     # broadcast a3
    vpaddq  %ymm5, %ymm6, %ymm6     # s+a0+a1+a2+a3
    vmovupd %ymm6, 24(%rdx)         # out[3] = s+a0+a1+a2+a3
    
    # Update carry sum for next 4 elements
    vmovq   %ymm6, %xmm7
    vmovq   %xmm7, %rax             # rax = s + a0+a1+a2+a3 (our new sum)
    
    # Move pointers forward
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    
    # Check if we can process 4 more
    cmpq    $4, %rdi
    jge     .Lprocess_4
    jmp     .Lscalar_only

.Lprocess_4:
    cmpq    $4, %rdi
    jl      .Lscalar_only
    
    # Load 4 elements
    vmovupd (%rsi), %ymm1           # ymm1 = [a0,a1,a2,a3]
    
    # Compute prefix sums sequentially
    vpextrq $0, %xmm1, %r10         # r10 = a0
    addq    %rax, %r10              # r10 = s + a0
    movq    %r10, (%rdx)            # out[0] = s+a0
    
    vpextrq $1, %xmm1, %r11         # r11 = a1
    addq    %r10, %r11              # r11 = s+a0+a1
    movq    %r11, 8(%rdx)           # out[1] = s+a0+a1
    
    vextracti128 $1, %ymm1, %xmm2   # xmm2 = [a2,a3]
    vpextrq $0, %xmm2, %r12         # r12 = a2
    addq    %r11, %r12              # r12 = s+a0+a1+a2
    movq    %r12, 16(%rdx)          # out[2] = s+a0+a1+a2
    
    vpextrq $1, %xmm2, %r13         # r13 = a3
    addq    %r12, %r13              # r13 = s+a0+a1+a2+a3
    movq    %r13, 24(%rdx)          # out[3] = s+a0+a1+a2+a3
    
    movq    %r13, %rax              # sum = s+a0+a1+a2+a3
    
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

.Lscalar_only:
    # Process remaining elements scalar
    testq   %rdi, %rdi
    jle     .Ldone
    
.Lscalar_loop:
    movq    (%rsi), %r10
    addq    %rax, %r10
    movq    %r10, (%rdx)
    movq    %r10, %rax              # update sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    # Restore registers and return
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size prefix_sum, .-prefix_sum
