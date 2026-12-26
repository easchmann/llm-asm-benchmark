    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor     %rax, %rax          # running sum (scalar)

    # If n < 8, just do scalar loop
    cmp     $8, %rdi
    jl      .L_scalar_only

    # Vectorized path for n >= 8
    leaq    -8(%rdi), %rcx     # last index that can start a full 8-element block
    xor     %r8, %r8            # current vector index (0-based, processes 8 at a time)

.L_vector_loop:
    # Load block a[i..i+7]
    vmovdqu (%rsi,%r8,8), %ymm0

    # Compute intra-block prefix sum (in-place in ymm0) using shifts and adds
    # This transforms [A0, A1, A2, A3, A4, A5, A6, A7] into
    # [A0, A0+A1, A0+A1+A2, ..., sum of first 8]
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Add previous running sum to each element
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rdx,%r8,8)

    # Update running sum with last element of this block (index i+7)
    vextracti128 $1, %ymm0, %xmm1
    vpshufd $0xFF, %xmm1, %xmm1
    vmovq   %xmm1, %rax

    # Advance i by 8
    add     $8, %r8
    cmp     %rcx, %r8
    jle     .L_vector_loop

    # After loop, r8  = first index not processed by vector loop.
    # If r8 == n, we are done.
    cmpq    %rdi, %r8
    jge     .L_done

    # Scalar tail loop for remaining elements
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
