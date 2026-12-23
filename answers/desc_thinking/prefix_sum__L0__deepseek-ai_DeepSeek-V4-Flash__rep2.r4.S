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
    xorl    %eax, %eax              # eax = 0 (scalar accumulator)
    vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = 0 (carry sum broadcast)

    # Check if n >= 4 for SIMD
    cmpq    $4, %rdi
    jl      .Lscalar_only

    # Process 4 elements at a time with AVX2
    movq    %rdi, %r8               # r8 = remaining count
    xorl    %r9d, %r9d              # r9 = index = 0

.Lvector_loop:
    cmpq    $4, %r8
    jl      .Lvector_tail

    # Load 4 elements into ymm1: [a0, a1, a2, a3]
    vmovupd (%rsi,%r9,8), %ymm1

    # Compute prefix sums within the vector
    # out[0] = s + a0
    vpermq  $0x00, %ymm1, %ymm2     # broadcast a0
    vpaddq  %ymm0, %ymm2, %ymm2     # s+a0
    vmovq   %xmm2, (%rdx,%r9,8)     # out[0]

    # out[1] = s + a0 + a1
    vpermq  $0x55, %ymm1, %ymm3     # broadcast a1
    vpaddq  %ymm2, %ymm3, %ymm3     # s+a0+a1
    vmovq   %xmm3, 8(%rdx,%r9,8)    # out[1]

    # out[2] = s + a0 + a1 + a2
    vpermq  $0xAA, %ymm1, %ymm4     # broadcast a2
    vpaddq  %ymm3, %ymm4, %ymm4     # s+a0+a1+a2
    vmovq   %xmm4, 16(%rdx,%r9,8)   # out[2]

    # out[3] = s + a0 + a1 + a2 + a3
    vpermq  $0xFF, %ymm1, %ymm5     # broadcast a3
    vpaddq  %ymm4, %ymm5, %ymm5     # s+a0+a1+a2+a3
    vmovq   %xmm5, 24(%rdx,%r9,8)   # out[3]

    # Extract the last sum to continue accumulating
    vextracti128 $1, %ymm5, %xmm6
    vmovq   %xmm6, %rax             # rax = total sum of this block

    # Update carry sum for next 4 elements
    vpermq  $0x00, %ymm6, %ymm0     # broadcast the new sum

    # Advance pointers
    addq    $4, %r9
    subq    $4, %r8
    jmp     .Lvector_loop

.Lvector_tail:
    # Handle remaining elements with scalar loop
    testq   %r8, %r8
    jle     .Ldone

    # Adjust pointers to remaining portion
    leaq    (%rsi,%r9,8), %rsi
    leaq    (%rdx,%r9,8), %rdx
    movq    %r8, %rdi
    jmp     .Lscalar_only

.Lscalar_only:
    testq   %rdi, %rdi
    jle     .Ldone

.Lscalar_loop:
    movq    (%rsi), %r10
    addq    %rax, %r10
    movq    %r10, (%rdx)
    movq    %r10, %rax
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size prefix_sum, .-prefix_sum
