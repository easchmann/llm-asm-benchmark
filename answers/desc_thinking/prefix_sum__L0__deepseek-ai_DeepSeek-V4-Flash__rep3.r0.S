    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor     %rax, %rax          # running sum (scalar)
    
    # Handle small n with scalar loop
    cmp     $8, %rdi
    jl      .L_scalar_loop
    
    # Vectorized path
    leaq    -8(%rdi), %rcx     # max index for vector processing
    xor     %r8, %r8            # vector index (0-based)
    
    # Process in chunks of 8 longs (64 bytes)
    .L_vector_loop:
        vmovdqu (%rsi,%r8,8), %ymm0   # load a[i..i+7]
        vmovdqu (%rsi,%r8,8), %ymm1   # load again for offset computation
        vpslldq $8, %ymm0, %ymm2      # shift left by 8 bytes = previous element
        vpaddq  %ymm2, %ymm1, %ymm1   # cumulative sums within block
        vpslldq $8, %ymm1, %ymm2      # shift again
        vpaddq  %ymm2, %ymm1, %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        
        # Add the running sum from previous block
        vmovq   %rax, %xmm2
        vpbroadcastq %xmm2, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        
        # Store result
        vmovdqu %ymm1, (%rdx,%r8,8)
        
        # Update running sum from last element of this block
        vextracti128 $1, %ymm1, %xmm3
        vpshufd $0xFF, %xmm3, %xmm3
        vmovq   %xmm3, %rax
        
        # Advance
        add     $8, %r8
        cmp     %rcx, %r8
        jle     .L_vector_loop
    
    # Vector processing complete, handle remaining elements (< 8)
    add     %r8, %r8
    shrq    $3, %r8
    # r8 now = number of 8-element blocks processed (in multiples of 8 indices)
    
    # Handle remaining tail (n % 8)
    movq    %r8, %rcx          # save processed count
    imulq   $8, %rcx, %rcx     # convert to index
    cmpq    %rdi, %rcx
    jge     .L_done
    
    # Scalar tail loop
    .L_scalar_loop:
        movq    (%rsi,%rcx,8), %r9
        addq    %r9, %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .L_scalar_loop
    jmp     .L_done
    
    # Fallback scalar for small n (n < 8)
.L_scalar_only:
    xor     %rcx, %rcx
    jmp     .L_scalar_loop

.L_done:
    ret
    .size prefix_sum, .-prefix_sum
