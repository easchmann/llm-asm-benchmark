    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers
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

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1 (base)
    movq    %r8,  %rbx      # rbx = y_2 (base)

    # Check n == 0
    testq   %r12, %r12
    jz      .L_done

    # Row stride in bytes: n * 8
    movq    %r12, %r8
    shlq    $3, %r8         # r8 = row_stride (bytes)

    # ---------------------------------------------------------
    # x1 = x1 + A * y_1
    # ---------------------------------------------------------
    xorq    %rcx, %rcx      # i = 0

.L_loop1:
    cmpq    %r12, %rcx
    jae     .L_start_x2

    # Compute row start address: A + i * n * 8
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    leaq    (%r9, %rdx, 8), %rdx    # rdx = &A[i, 0]

    # Reset working pointer for y_1
    movq    %r15, %rsi      # rsi = y_1 (working)

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %xmm2, %xmm2, %xmm2

    movq    %r12, %rdi      # rdi = n (counter)

.L_vec1:
    cmpq    $8, %rdi
    jb      .L_scalar1

    vmovupd (%rsi), %ymm3
    vmovupd 32(%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmovupd 32(%rdx), %ymm6

    vfmadd231pd %ymm3, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .L_vec1

.L_scalar1:
    testq   %rdi, %rdi
    jz      .L_accum1

.L_s_loop1:
    vmovsd  (%rdx), %xmm7
    vmovsd  (%rsi), %xmm8
    vfmadd231sd %xmm7, %xmm8, %xmm2
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jnz     .L_s_loop1

.L_accum1:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0

    # Add to x1[i]
    vaddsd  (%r13, %rcx, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rcx, 8)

    incq    %rcx
    jmp     .L_loop1

.L_start_x2:
    # ---------------------------------------------------------
    # x2 = x2 + A^T * y_2
    # ---------------------------------------------------------
    xorq    %rcx, %rcx      # j = 0

.L_loop2:
    cmpq    %r12, %rcx
    jae     .L_done

    # Compute column start address: A + j * 8
    leaq    (%r9, %rcx, 8), %rdx    # rdx = &A[0, j]

    # Working pointer for y_2
    movq    %rbx, %rsi      # rsi = y_2 (working)

    vxorpd  %xmm0, %xmm0, %xmm0

    movq    %r12, %rdi      # rdi = n (counter)

.L_s_loop2:
    # A is strided by row_stride (%r8); y_2 is contiguous.
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rsi), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    addq    %r8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jnz     .L_s_loop2

.L_accum2:
    vaddsd  (%r14, %rcx, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rcx, 8)

    incq    %rcx
    jmp     .L_loop2

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
