.text
.globl prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = out (output array)

    # Handle n < 4 with a scalar loop
    cmp $4, %rdi
    jae .L_vector_loop

.L_scalar_loop:
    test %rdi, %rdi
    jz .L_done
    mov (%rsi), %rax
    add %rax, %rcx          # rcx holds running sum
    mov %rcx, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .L_scalar_loop

.L_vector_loop:
    # Vectorized main loop: process 4 elements per iteration
    # ymm0 = running sum broadcast (4 x int64)
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1  # accumulator for next iter broadcast

.L_vec_body:
    # Load 4 elements
    vmovdqu (%rsi), %ymm2
    # Add running sum
    vpaddq %ymm0, %ymm2, %ymm2
    # Inclusive scan inside the vector (Blelloch-style for 4 lanes)
    # Step 1: shift by 1 element (8 bytes)
    vpermq $0b10010001, %ymm2, %ymm3   # [a3, a0, a1, a2] per 128-bit lane
    vpaddq %ymm2, %ymm3, %ymm2
    # Step 2: shift by 2 elements
    vpermq $0b11101110, %ymm2, %ymm3   # [a2, a3, a0, a1] per lane
    vpaddq %ymm2, %ymm3, %ymm2
    # Now %ymm2 holds inclusive prefix sums within each 128-bit lane
    # Fix cross-lane dependency: add high-lane total to low lane
    vextracti128 $1, %ymm2, %xmm3       # high 128 bits
    vpaddq %xmm3, %xmm2, %xmm2          # add high[0] to low[0], high[1] to low[1] (wrong lanes but we only need last element)
    # Better: extract last element of high lane and broadcast
    vmovd %xmm3, %rax                   # move low 64 bits of xmm3 (which is high[0]) to rax
    vpbroadcastq %rax, %ymm1            # broadcast for next iteration
    vinserti128 $1, %xmm2, %ymm1, %ymm1 # combine with low lane (garbage high, will be overwritten)
    # Actually simpler: just store current, update ymm0 for next iteration
    vmovdqu %ymm2, (%rdx)
    # Prepare running sum for next iteration: last element of current vector
    vpermq $0b11111111, %ymm2, %ymm0    # broadcast last element (index 3 of each lane -> index 3 overall)
    # But vpermq with 0xFF broadcasts lane3 of each 128-bit lane.
    # We need the very last element (index 3 of high lane).
    # Use vpextrq + vpbroadcastq as above.
    vmovd %xmm3, %rax                   # xmm3 holds high 128 bits, low 64 is last element
    vpbroadcastq %rax, %ymm0

    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    cmp $4, %rdi
    jae .L_vec_body

    # Remainder
    test %rdi, %rdi
    jz .L_done
    jmp .L_scalar_loop

.L_done:
    ret

.size prefix_sum, .-prefix_sum
