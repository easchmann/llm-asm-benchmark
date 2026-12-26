.globl mvt
mvt:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # x1
    movq %rdx, %r13          # x2
    movq %rcx, %r14          # y_1
    movq %r8,  %r15          # y_2
    movq %r9,  %rbp          # A

    # Compute row byte stride: n * 8
    leaq (,%rbx,8), %rax     # rax = n*8
    movq %rax, %r11          # r11 = row_stride

    # ------------------------------------------------------------
    # Loop A: x1 += A * y_1
    # For each row i:
    #   sum = dot(row_i, y_1)
    #   x1[i] += sum
    # ------------------------------------------------------------
    xorq %r10, %r10          # i = 0
    movq %rbp, %rcx          # A_row = A (row pointer)

.L_loopA_outer:
    cmpq %rbx, %r10
    jge .L_loopA_done

    # Initialize vector accumulator (4 doubles) to zero
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner vector loop over j = 0 .. (n/4)*4 - 1, step 4
    xorq %rdx, %rdx          # j = 0
    movq %rbx, %rax          # n
    shrq $2, %rax            # n/4 (integer)
    testq %rax, %rax
    jz .L_loopA_scalar

.L_loopA_vector:
    vmovupd (%rcx,%rdx,8), %ymm1
    vmovupd (%r14,%rdx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rdx
    decq %rax
    jnz .L_loopA_vector

.L_loopA_scalar:
    # Handle remainder (0..3 elements)
    movq %rbx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L_loopA_finish_row

    # Use xmm0 as scalar accumulator (low lane)
    vmovdqa %ymm0, %ymm0     # just to keep YMM0 intact; we'll use xmm1 for scalar

.L_loopA_rem_loop:
    movsd (%rcx,%rdx,8), %xmm1
    mulsd (%r14,%rdx,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0    # adds to low lane of xmm0

    incq %rdx
    decq %rax
    jnz .L_loopA_rem_loop

.L_loopA_finish_row:
    # Horizontal add ymm0 (4 doubles) to scalar -> sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = low + high 2
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = sum of 4

    # x1[i] += sum
    addpd (%r12,%r10,8), %xmm0    # note: addpd to avoid clobbering xmm0? Use addsd only
    # safer: reload and add low element
    movsd (%r12,%r10,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r12,%r10,8)

    # next row
    addq %r11, %rcx          # A_row += row_stride
    incq %r10
    jmp .L_loopA_outer

.L_loopA_done:

    # ------------------------------------------------------------
    # Loop B: x2 += A^T * y_2   (rank-1 update per row of A)
    # For each row j of A:
    #   scale = y_2[j]
    #   x2[0..n-1] += scale * A[j][0..n-1]
    # ------------------------------------------------------------
    xorq %r10, %r10          # j = 0
    movq %rbp, %rcx          # A_row = A

.L_loopB_outer:
    cmpq %rbx, %r10
    jge .L_loopB_done

    # load scale = y_2[j]
    movsd (%r15,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [scale]*4

    # Inner vector loop over i = 0 .. (n/4)*4 -1, step 4
    xorq %rdx, %rdx          # i = 0
    movq %rbx, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L_loopB_scalar

.L_loopB_vector:
    vmovupd (%rcx,%rdx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rdx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rdx,8)

    addq $4, %rdx
    decq %rax
    jnz .L_loopB_vector

.L_loopB_scalar:
    movq %rbx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L_loopB_next_row

.L_loopB_rem_loop:
    movsd (%rcx,%rdx,8), %xmm1
    mulsd %xmm0, %xmm1          # low lane of ymm0 has scale
    addsd (%r13,%rdx,8), %xmm1
    movsd %xmm1, (%r13,%rdx,8)

    incq %rdx
    decq %rax
    jnz .L_loopB_rem_loop

.L_loopB_next_row:
    addq %r11, %rcx          # A_row += row_stride
    incq %r10
    jmp .L_loopB_outer

.L_loopB_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    ret
