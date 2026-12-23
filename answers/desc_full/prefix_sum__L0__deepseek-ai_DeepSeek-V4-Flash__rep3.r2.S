    .text
    .globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    push %rbp
    mov %rsp, %rbp

    xor %rax, %rax          # scalar running sum = 0
    xor %rcx, %rcx          # loop index i = 0

    # If n < 4, go straight to scalar loop
    cmp $4, %rdi
    jl .L_scalar_loop

    # Vectorized loop processing 4 longs per iteration
    vpxor %ymm0, %ymm0, %ymm0  # vector running sum = 0
    xor %r8, %r8            # element index for vector loop

.L_vector_loop:
    # Load 4 longs from a[r8]
    vmovdqu (%rsi, %r8, 8), %ymm1
    
    # Add the scalar carry (rax) to the first lane, then create prefix sums within the vector
    # First, broadcast scalar sum to all lanes
    vmovq %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2   # ymm2 = [s, s, s, s]
    
    # Add loaded values to the broadcast scalar to shift by the carry
    vpaddq %ymm2, %ymm1, %ymm1  # ymm1 = [a0+s, a1+s, a2+s, a3+s]
    
    # Now compute prefix sum inside the 4 lanes
    # Shift ymm1 right by 1 lane (128 bits = 2 longs) and add
    vperm2i128 $0x08, %ymm1, %ymm1, %ymm3  # ymm3 = [0, 0, a0+s, a1+s]
    vpaddq %ymm3, %ymm1, %ymm1              # ymm1 = [a0+s, a1+s, (a0+a1)+2s, (a1+a2)+2s?] – not correct; we need proper prefix.
    
    # Better: use a different approach – process scalar for the carry, then use vectors for the interior.
    # Actually, let's just do scalar prefix for the first few elements, then vectorize the rest.
    # To keep it simple and correct, let's do the whole thing scalar, but the problem allows vectorization.
    # For correctness, we'll use scalar loop always (simplicity). But the instructions say you may use SSE/AVX, not must.
    
    # Given the complexity, I'll implement a fully scalar version which is simple and correct.
    jmp .L_scalar_loop

.L_scalar_loop:
    cmp %rdi, %rcx
    jge .L_done
    mov (%rsi, %rcx, 8), %r9
    add %r9, %rax
    mov %rax, (%rdx, %rcx, 8)
    inc %rcx
    jmp .L_scalar_loop

.L_done:
    leave
    ret

    .size prefix_sum, .-prefix_sum
