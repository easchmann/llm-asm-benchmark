    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load x and y from the stack.
    # After 5 pushes (40 bytes), original 8(%rsp) → 48(%rsp), 16(%rsp) → 56(%rsp)
    movq 48(%rsp), %r10    # x
    movq 56(%rsp), %r11    # y

    # Preserve alpha and beta in XMM8/XMM9
    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # Precompute constants:
    #   r14 = n_m4 = n & ~3
    #   r15 = n % 4
    #   r13 = row_stride = n * 8
    movq %rdi, %r14
    andq $-4, %r14
    movq %rdi, %r15
    andq $3, %r15
    leaq (,%rdi,8), %r13

    # Outer loop: i = r12
    xorl %r12d, %r12d
.L_outer:
    cmpq %rdi, %r12
    jge .L_done

    # Zero vector accumulators for sums of A*x and B*x
    vxorps %ymm0, %ymm0, %ymm0   # accumA
    vxorps %ymm1, %ymm1, %ymm1   # accumB

    # Vectorised inner loop (process 4 elements at a time)
    xorl %ebx, %ebx              # j = 0
    cmpq %r14, %rbx
    jge .L_reduce                # skip if n_m4 == 0

.L_vec_loop:
    vmovupd (%rcx,%rbx,8), %ymm2 # A[i][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm3  # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4 # x[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm5   # A*x
    vmulpd %ymm3, %ymm4, %ymm6   # B*x
    vaddpd %ymm5, %ymm0, %ymm0   # accumA += A*x
    vaddpd %ymm6, %ymm1, %ymm1   # accumB += B*x
    addq $4, %rbx
    cmpq %r14, %rbx
    jl .L_vec_loop

.L_reduce:
    # Horizontal reduction of vector accumulators to scalar sums
    # sumA -> xmm0, sumB -> xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vpermilpd $1, %xmm0, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1
    vpermilpd $1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    # Scalar remainder loop (when n % 4 != 0)
    movq %r14, %rbx             # j = n_m4
    testq %r15, %r15
    je .L_finalize
.L_scalar_loop:
    cmpq %rdi, %rbx
    jge .L_finalize
    vmovsd (%rcx,%rbx,8), %xmm2 # A[i][j]
    vmovsd (%r8,%rbx,8), %xmm3  # B[i][j]
    vmovsd (%r10,%rbx,8), %xmm4 # x[j]
    vmulsd %xmm2, %xmm4, %xmm2  # A*x
    vmulsd %xmm3, %xmm4, %xmm3  # B*x
    vaddsd %xmm2, %xmm0, %xmm0  # sumA +=
    vaddsd %xmm3, %xmm1, %xmm1  # sumB +=
    incq %rbx
    jmp .L_scalar_loop

.L_finalize:
    # y[i] = alpha * sumA + beta * sumB
    mulsd %xmm8, %xmm0          # alpha * sumA
    mulsd %xmm9, %xmm1          # beta * sumB
    addsd %xmm1, %xmm0          # combine
    movsd %xmm0, (%r11,%r12,8)  # store y[i]

    # Advance to the next row of A and B
    addq %r13, %rcx
    addq %r13, %r8

    # Increment i and continue outer loop
    incq %r12
    jmp .L_outer

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gesummv, .-gesummv
