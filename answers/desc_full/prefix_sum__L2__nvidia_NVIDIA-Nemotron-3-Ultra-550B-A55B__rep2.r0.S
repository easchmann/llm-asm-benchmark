.section .text
.global prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments:
    #   rdi = n (long)
    #   rsi = a (const long*)
    #   rdx = out (long*)
    
    mov %rdi, %r8              # Save n in r8 (caller-saved)
    cmp $3, %r8
    jbe .L_scalar_only         # If n <= 3, use scalar path

    # Vectorized loop (AVX2) processing 4 elements per iteration
    vpxor %xmm0, %xmm0, %xmm0  # running_sum = 0
    vpbroadcastq %xmm0, %ymm0  # Broadcast to all 4 lanes of ymm0

    mov %r8, %rcx
    shr $2, %rcx               # rcx = n / 4
    test %rcx, %rcx
    jz .L_scalar_remainder

.L_vector_loop:
    vmovdqu (%rsi), %ymm1      # Load 4 elements (unaligned)
    vextracti128 $1, %ymm1, %xmm2  # xmm2 = high 128 bits (elements 2,3)
    # %xmm1 = low 128 bits of %ymm1 (elements 0,1)

    # Inclusive scan low lane (xmm1: [a0, a1])
    vpslldq $8, %xmm1, %xmm3   # xmm3 = [0, a0]
    vpaddq %xmm3, %xmm1, %xmm1 # xmm1 = [a0, a0+a1]

    # Inclusive scan high lane (xmm2: [a2, a3])
    vpslldq $8, %xmm2, %xmm3   # xmm3 = [0, a2]
    vpaddq %xmm3, %xmm2, %xmm2 # xmm2 = [a2, a2+a3]

    # Add running sum to low lane
    vpaddq %xmm0, %xmm1, %xmm1 # xmm0 is low 128 of ymm0 (broadcasted sum)

    # Propagate low lane sum to high lane
    vpsrldq $8, %xmm1, %xmm3   # xmm3 low qword = a0+a1 (sum of low lane)
    vpbroadcastq %xmm3, %xmm3  # xmm3 = [sum_low, sum_low]
    vpaddq %xmm3, %xmm2, %xmm2 # Add sum_low to high lane

    # Add running sum to high lane
    vpaddq %xmm0, %xmm2, %xmm2

    # Store results
    vmovdqu %xmm1, (%rdx)
    vmovdqu %xmm2, 16(%rdx)

    # Update running sum: last element of high lane (total sum so far)
    vpsrldq $8, %xmm2, %xmm0   # xmm0 low qword = new total sum
    vpbroadcastq %xmm0, %ymm0  # Broadcast for next iteration

    add $32, %rsi              # Advance input pointer (4 * 8)
    add $32, %rdx              # Advance output pointer
    dec %rcx
    jnz .L_vector_loop

.L_scalar_remainder:
    # Transfer running sum to scalar register
    vmovq %xmm0, %rax          # rax = running_sum (low 64 bits of xmm0)

    mov %r8, %rcx
    and $3, %rcx               # rcx = n % 4
    test %rcx, %rcx
    jz .L_done

.L_scalar_loop:
    mov (%rsi), %r9            # Load element (r9 caller-saved)
    add %r9, %rax              # running_sum += element
    mov %rax, (%rdx)           # Store prefix sum
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_scalar_loop

.L_done:
    vzeroupper                 # Clean upper YMM state for caller
    ret

.L_scalar_only:
    # Pure scalar fallback for n <= 3
    xor %rax, %rax             # running_sum = 0
    mov %rdi, %rcx             # rcx = n
    test %rcx, %rcx
    jz .L_done

.L_scalar_only_loop:
    mov (%rsi), %r9
    add %r9, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_scalar_only_loop
    jmp .L_done

.size prefix_sum, .-prefix_sum
