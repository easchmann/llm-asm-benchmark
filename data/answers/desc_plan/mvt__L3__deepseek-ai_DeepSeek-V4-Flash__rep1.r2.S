.globl mvt
mvt:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store arguments in callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # x1
    movq %rdx, %r13          # x2
    movq %rcx, %r14          # y_1
    movq %r8,  %r15          # y_2
    movq %r9,  %rbp          # A

    # Compute row byte stride: n * 8
    leaq (,%rbx,8), %r9      # r9 = n*8

    # ==================================================================
    # Loop 1: x1 += A * y_1
    # For each row i:
    #   sum = dot(row_i, y_1) = sum_j A[i*n+j] * y_1[j]
    #   x1[i] += sum
    # ==================================================================
    xorq %r10, %r10          # i = 0
    movq %rbp, %rdx          # p_row = A (row pointer)

.L1_outer:
    cmpq %rbx, %r10
    jge .L1_done

    # Initialize scalar sum accumulator to 0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # Inner loop over j
    xorq %r11, %r11          # j = 0
.L1_inner:
    cmpq %rbx, %r11
    jge .L1_row_end

    movsd (%rdx,%r11,8), %xmm1      # A[i*n + j]
    mulsd (%r14,%r11,8), %xmm1      # * y_1[j]
    addsd %xmm1, %xmm0              # sum += product

    incq %r11
    jmp .L1_inner

.L1_row_end:
    # x1[i] += sum
    movsd (%r12,%r10,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r12,%r10,8)

    # Advance to next row
    addq %r9, %rdx           # p_row += n*8
    incq %r10
    jmp .L1_outer

.L1_done:

    # ==================================================================
    # Loop 2: x2 += A^T * y_2
    # For each row j of A:
    #   scale = y_2[j]
    #   x2[i] += scale * A[j*n+i]   for all i
    # ==================================================================
    xorq %r10, %r10          # j (row index) = 0
    movq %rbp, %rdx          # p_row = A

.L2_outer:
    cmpq %rbx, %r10
    jge .L2_done

    movsd (%r15,%r10,8), %xmm0      # scale = y_2[j]

    # Inner loop over i
    xorq %r11, %r11          # i = 0
.L2_inner:
    cmpq %rbx, %r11
    jge .L2_row_end

    movsd (%rdx,%r11,8), %xmm1      # A[j*n + i]
    mulsd %xmm0, %xmm1              # * scale
    addsd (%r13,%r11,8), %xmm1      # + x2[i]
    movsd %xmm1, (%r13,%r11,8)      # store back

    incq %r11
    jmp .L2_inner

.L2_row_end:
    # Advance to next row
    addq %r9, %rdx           # p_row += n*8
    incq %r10
    jmp .L2_outer

.L2_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    ret
