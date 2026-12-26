.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved register r12
    pushq %r12

    # Arguments (System V AMD64):
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (const double*)
    # rdx = B (const double*)
    # rcx = tmp (double*)
    # r8  = x (const double*)
    # r9  = y (double*)

    # Copy n to r10 (caller-saved)
    movq %rdi, %r10
    # r11 = row_stride = n * 8 (bytes)
    movq %r10, %r11
    salq $3, %r11
    # r12 = vec_limit = (n & ~3) * 8 = (n*8) & ~31
    movq %r11, %r12
    andq $-32, %r12

    # Outer loop counter in rdi (reuse)
    movq %r10, %rdi

    # Zero vector accumulators (re-zeroed each outer iteration)
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

outer_loop:
    # Re-zero accumulators for this row
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Vectorized inner loop (4 doubles per iteration)
    xorq %rax, %rax
inner_vec_loop:
    vmovupd (%rsi,%rax), %ymm4      # load A row segment
    vmovupd (%rdx,%rax), %ymm5      # load B row segment
    vmovupd (%r8,%rax), %ymm6       # load x segment
    vmulpd %ymm6, %ymm4, %ymm4      # A * x
    vmulpd %ymm6, %ymm5, %ymm5      # B * x
    vaddpd %ymm4, %ymm2, %ymm2      # accumulate tmp
    vaddpd %ymm5, %ymm3, %ymm3      # accumulate y
    addq $32, %rax
    cmpq %r12, %rax
    jne inner_vec_loop

    # Horizontal sum of ymm2 -> xmm2 (tmp_sum)
horizontal_sum:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Horizontal sum of ymm3 -> xmm3 (y_sum)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Scalar cleanup for remaining elements (n % 4)
    cmpq %r11, %rax
    je store_results
inner_scalar_loop:
    movsd (%rsi,%rax), %xmm4
    movsd (%rdx,%rax), %xmm5
    movsd (%r8,%rax), %xmm6
    mulsd %xmm6, %xmm4
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm3
    addq $8, %rax
    cmpq %r11, %rax
    jne inner_scalar_loop

store_results:
    # Store tmp[i] = tmp_sum
    movsd %xmm2, (%rcx)
    # Compute y[i] = alpha * tmp_sum + beta * y_sum
    mulsd %xmm0, %xmm2        # alpha * tmp_sum
    mulsd %xmm1, %xmm3        # beta * y_sum
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9)        # store y[i]

    # Advance to next row / element
    addq %r11, %rsi           # next row of A
    addq %r11, %rdx           # next row of B
    addq $8, %rcx             # next tmp
    addq $8, %r9              # next y

    # Decrement outer loop counter
    decq %rdi
    jnz outer_loop

    # Restore r12 and return
    popq %r12
    ret

.size gesummv, .-gesummv
