.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    cmpq $4, %rdi
    jl .L_scalar_small

    # n >= 4: vectorized loop
    movq %rdi, %rcx
    shrq $2, %rcx          # rcx = n / 4
    xorq %r8, %r8          # r8 = carry (running sum)

.L_vector_loop:
    vmovdqu (%rsi), %ymm0      # load 4 elements

    # Split into low and high 128-bit halves
    vmovdqa %xmm0, %xmm1       # xmm1 = low  [a0, a1]
    vextracti128 $1, %ymm0, %xmm2  # xmm2 = high [a2, a3]

    # Inclusive scan of low half: [a0, a0+a1]
    vpsrldq $8, %xmm1, %xmm3
    vpaddq %xmm3, %xmm1, %xmm1

    # Inclusive scan of high half: [a2, a2+a3]
    vpsrldq $8, %xmm2, %xmm3
    vpaddq %xmm3, %xmm2, %xmm2

    # sum_low = a0+a1 (second element of low scan)
    vpextrq $1, %xmm1, %r9
    # Broadcast sum_low to both lanes of xmm3
    vpbroadcastq %r9, %xmm3
    # Add sum_low to high scan: [a2+sum_low, a2+a3+sum_low]
    vpaddq %xmm3, %xmm2, %xmm2

    # Combine low and high scans into ymm1
    vinserti128 $0, %xmm1, %ymm0, %ymm1
    vinserti128 $1, %xmm2, %ymm1, %ymm1

    # Add global carry (r8) to all 4 elements
    vpbroadcastq %r8, %ymm2
    vpaddq %ymm2, %ymm1, %ymm1

    # Store result
    vmovdqu %ymm1, (%rdx)

    # Update global carry: add total sum of this chunk (last element of combined scan)
    # The total sum is the second element of xmm2 (which is a2+a3+sum_low)
    vpextrq $1, %xmm2, %r9
    addq %r9, %r8

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .L_vector_loop

    # Handle remainder (n % 4)
    movq %rdi, %rcx
    andq $3, %rcx
    jz .L_done

.L_scalar_loop:
    testq %rcx, %rcx
    jz .L_done
.L_scalar_loop_body:
    movq (%rsi), %r9
    addq %r9, %r8
    movq %r8, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .L_scalar_loop_body
    jmp .L_done

.L_scalar_small:
    # n < 4: purely scalar
    movq %rdi, %rcx
    xorq %r8, %r8
    jmp .L_scalar_loop

.L_done:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
