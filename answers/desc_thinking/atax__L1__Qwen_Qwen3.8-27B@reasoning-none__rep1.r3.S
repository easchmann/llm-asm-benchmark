    .text
    .globl atax
    .type atax, @function

atax:
    # System V calling convention:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Save callee-saved registers we will use
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    pushq %r11

    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # r11 = tmp

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # x
    movq %r8, %rbx       # y
    movq %r9, %r11       # tmp

    # Initialize y[j] = 0 for j = 0..n-1
    # Use vectorized zeroing
    movq %r13, %rax
    xorl %esi, %esi      # index in elements

zero_y:
    cmpq %rax, %rsi
    jge zero_y_done
    # We can zero 4 doubles at a time (32 bytes) with movaps
    # Check if we have at least 4 elements left
    movq %rax, %rcx
    subq %rsi, %rcx
    cmpq $4, %rcx
    jl zero_y_scalar
    xorps %xmm0, %xmm0
    xorps %xmm1, %xmm1
    movaps %xmm0, (%rbx,%rsi,8)
    movaps %xmm1, 16(%rbx,%rsi,8)
    addq $4, %rsi
    jmp zero_y
zero_y_scalar:
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rsi,8)
    addq $1, %rsi
    jmp zero_y
zero_y_done:

    # Main loop over rows i = 0..m-1
    xorq %rcx, %rcx      # i = 0
row_loop:
    cmpq %r12, %rcx
    jge row_loop_end

    # For row i, compute tmp[i] = sum_j A[i][j] * x[j]
    # A[i][j] is at A + i*n + j
    # x[j] is at x + j

    # Compute base pointer for row i: A + i*n
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r14, %rax      # rax = A + i*n = pointer to row i

    # Compute dot product of row i and x using scalar loop
    xorl %esi, %esi      # j = 0
    xorps %xmm0, %xmm0   # accumulator = 0.0
    xorps %xmm1, %xmm1   # temp

scalar_dot:
    cmpq %r13, %rsi
    jge scalar_dot_done
    vmovsd (%rax,%rsi,8), %xmm2
    vmovsd (%r15,%rsi,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rsi
    jmp scalar_dot
scalar_dot_done:

    # Store dot product to tmp[i]
    vmovsd %xmm0, (%r11,%rcx,8)

    # Load tmp[i] into a register for the next phase
    vmovsd (%r11,%rcx,8), %xmm1   # xmm1 = tmp[i]

    # For each j, y[j] += A[i][j] * tmp[i]
    xorl %esi, %esi      # j = 0
update_y:
    cmpq %r13, %rsi
    jge update_y_done
    vmovsd (%rax,%rsi,8), %xmm2    # A[i][j]
    vmulsd %xmm1, %xmm2, %xmm2     # A[i][j] * tmp[i]
    vmovsd (%rbx,%rsi,8), %xmm3    # y[j]
    vaddsd %xmm3, %xmm2, %xmm2     # y[j] + A[i][j] * tmp[i]
    vmovsd %xmm2, (%rbx,%rsi,8)    # y[j] = result
    incq %rsi
    jmp update_y
update_y_done:

    # Next row
    incq %rcx
    jmp row_loop
row_loop_end:

    # Restore registers
    popq %r11
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    vzeroupper
    ret
    .size atax, .-atax
