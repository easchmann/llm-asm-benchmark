.section .rodata
.align 32
one_third:
    .double 0.33333333333333331, 0.33333333333333331, 0.33333333333333331, 0.33333333333333331

.section .text
.global jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rdi, %r10          # tsteps counter
    movq    %rsi, %r11          # n

    # Compute n-2, vector count, remainder, and vector end offset
    leaq    -2(%rsi), %r12      # r12 = n-2
    movq    %r12, %r13
    shrq    $2, %r13            # r13 = vec_count = (n-2)/4
    andq    $3, %r12            # r12 = remainder = (n-2)%4
    movq    %r13, %r14
    salq    $5, %r14            # r14 = vec_count * 32 (byte offset)

    # Load constant 1/3 into YMM3
    vmovupd one_third(%rip), %ymm3

    # Outer loop over time steps
.L_outer_loop:
    # ---------------------------------------------------------
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ---------------------------------------------------------
    xorq    %r8, %r8            # byte offset for A[i-1] (starts at 0 for i=1)
    testq   %r13, %r13
    jz      .L_B_scalar

.L_B_vector_loop:
    vmovupd (%rdx,%r8), %ymm0           # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd 8(%rdx,%r8), %ymm1          # A[i],   A[i+1], A[i+2], A[i+3]
    vmovupd 16(%rdx,%r8), %ymm2         # A[i+1], A[i+2], A[i+3], A[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%r8)          # store to B[i]..B[i+3]
    addq    $32, %r8
    cmpq    %r14, %r8
    jne     .L_B_vector_loop

.L_B_scalar:
    testq   %r12, %r12
    jz      .L_B_done
    movq    %r12, %r9           # remainder counter
.L_B_scalar_loop:
    vmovsd  (%rdx,%r8), %xmm0           # A[i-1]
    vaddsd  8(%rdx,%r8), %xmm0, %xmm0   # + A[i]
    vaddsd  16(%rdx,%r8), %xmm0, %xmm0  # + A[i+1]
    vmulsd  %xmm3, %xmm0, %xmm0         # * 1/3
    vmovsd  %xmm0, 8(%rcx,%r8)          # B[i]
    addq    $8, %r8
    decq    %r9
    jne     .L_B_scalar_loop
.L_B_done:

    # ---------------------------------------------------------
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ---------------------------------------------------------
    xorq    %r8, %r8
    testq   %r13, %r13
    jz      .L_A_scalar

.L_A_vector_loop:
    vmovupd (%rcx,%r8), %ymm0           # B[i-1], B[i], B[i+1], B[i+2]
    vmovupd 8(%rcx,%r8), %ymm1          # B[i],   B[i+1], B[i+2], B[i+3]
    vmovupd 16(%rcx,%r8), %ymm2         # B[i+1], B[i+2], B[i+3], B[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r8)          # store to A[i]..A[i+3]
    addq    $32, %r8
    cmpq    %r14, %r8
    jne     .L_A_vector_loop

.L_A_scalar:
    testq   %r12, %r12
    jz      .L_A_done
    movq    %r12, %r9
.L_A_scalar_loop:
    vmovsd  (%rcx,%r8), %xmm0
    vaddsd  8(%rcx,%r8), %xmm0, %xmm0
    vaddsd  16(%rcx,%r8), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%r8)
    addq    $8, %r8
    decq    %r9
    jne     .L_A_scalar_loop
.L_A_done:

    # Next time step
    decq    %r10
    jne     .L_outer_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
