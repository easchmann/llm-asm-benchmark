    .text
    .globl mvt
mvt:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    testq   %rdi, %rdi
    jle     .L_done

    movq    %rdi, %r10           # n
    xorl    %r12d, %r12d         # i = 0

.L_outer:
    cmpq    %r10, %r12
    jge     .L_done

    vxorpd  %ymm0, %ymm0, %ymm0  # acc1 = 0.0
    vxorpd  %ymm1, %ymm1, %ymm1  # acc2 = 0.0

    xorl    %r13d, %r13d         # j = 0

    # Compute row pointer: A + i*n
    movq    %r9, %rax
    imulq   %r10, %r12, %r14     # i*n
    leaq    (%rax,%r14,8), %r15  # row_ptr = A + i*n*8

.L_inner:
    cmpq    %r10, %r13
    jge     .L_inner_end

    # Check remaining count
    movq    %r10, %rax
    subq    %r13, %rax           # remaining
    cmpq    $4, %rax
    jl      .L_scalar

    # Vectorized: 4 elements at a time for row part
    vmovupd (%r15,%r13,8), %ymm2     # A[i][j..j+3]
    vmovupd (%rcx,%r13,8), %ymm3     # y_1[j..j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm0  # acc1 += A*y1

    # Transposed part: for each of 4 j's, add A[j][i]*y2[j]
    # We do this scalar to avoid complex indexing.
    movq    %r13, %rbx
    imulq   %r10, %rbx           # j*n
    addq    %r12, %rbx           # + i -> index = j*n + i
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r8,%r13,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm1

    incq    %r13
    movq    %r13, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r8,%r13,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm1

    incq    %r13
    movq    %r13, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r8,%r13,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm1

    incq    %r13
    movq    %r13, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r8,%r13,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm1

    # Advance j by 4
    addq    $4, %r13
    addq    $32, %r15            # row pointer += 4*8
    jmp     .L_inner

.L_scalar:
    # Scalar loop for remaining 0-3 elements
.L_scalar_loop:
    cmpq    %r10, %r13
    jge     .L_inner_end

    # Row part: A[i][j] * y1[j]
    movq    %r13, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%r9,%rbx,8), %xmm2      # A[i][j]
    vmovsd  (%rcx,%r13,8), %xmm3     # y1[j]
    vfmadd231sd %xmm2, %xmm3, %xmm0

    # Transposed part: A[j][i] * y2[j]
    # Same index formula: j*n + i
    vmovsd  (%r9,%rbx,8), %xmm4      # A[j][i] (same as above, because it's symmetric index)
    vmovsd  (%r8,%r13,8), %xmm5      # y2[j]
    vfmadd231sd %xmm4, %xmm5, %xmm1

    incq    %r13
    jmp     .L_scalar_loop

.L_inner_end:
    # Add acc1 to x1[i], acc2 to x2[i]
    vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)

    vaddsd  (%rdx,%r12,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r12,8)

    incq    %r12
    jmp     .L_outer

.L_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
