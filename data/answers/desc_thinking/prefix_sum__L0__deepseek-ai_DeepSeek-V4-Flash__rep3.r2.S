    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor     %rax, %rax          # running sum (scalar)

    # If n < 8, go to scalar loop
    cmp     $8, %rdi
    jl      .L_scalar_only

    # Vectorized path for n >= 8
    leaq    -8(%rdi), %rcx     # last index that can start a full 8-element block
    xor     %r8, %r8            # current index (0-based, processes 8 at a time)

.L_vector_loop:
    # Load block a[i..i+7]
    vmovdqu (%rsi,%r8,8), %ymm0

    # Intra-block prefix sum for each 128-bit lane separately
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Now ymm0 has lane 0: [A0, A0+A1, A0+A1+A2, A0+...+A3]
    #          lane 1: [A4, A4+A5, A4+A5+A6, A4+...+A7]

    # Fix cross-lane: add sum of first lane to all elements of second lane
    vextracti128 $0, %ymm0, %xmm1
    vpshufd $0xFF, %xmm1, %xmm1  # broadcast sum of first 4 elements (xmm1[63:0] = sum of lane 0)
    vinserti128 $1, %xmm1, %ymm0, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0  # add lane0 sum to lane1 elements

    # Now ymm0 = [A0, A0+A1, A0+A1+A2, A0+...+A3, A0+...+A3+A4, ..., A0+...+A7]

    # Add previous running sum (rax) to all elements
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rdx,%r8,8)

    # Update running sum with last element of block (index i+7)
    vextracti128 $1, %ymm0, %xmm1
    vpshufd $0xFF, %xmm1, %xmm1
    vmovq   %xmm1, %rax

    # Advance i by 8
    add     $8, %r8
    cmp     %rcx, %r8
    jle     .L_vector_loop

    # Tail handling
    cmpq    %rdi, %r8
    jge     .L_done

.L_scalar_tail:
    movq    (%rsi,%r8,8), %r9
    addq    %r9, %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    cmpq    %rdi, %r8
    jl      .L_scalar_tail
    jmp     .L_done

.L_scalar_only:
    xor     %r8, %r8
.L_scalar_only_loop:
    movq    (%rsi,%r8,8), %r9
    addq    %r9, %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    cmpq    %rdi, %r8
    jl      .L_scalar_only_loop

.L_done:
    ret
    .size prefix_sum, .-prefix_sum
