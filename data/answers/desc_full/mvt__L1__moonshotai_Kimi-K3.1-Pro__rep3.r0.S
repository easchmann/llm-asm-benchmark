    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    # Arguments:
    #   rdi = n, rsi = x1, rdx = x2
    #   rcx = y_1, r8 = y_2, r9 = A

    pushq   %r12
    pushq   %r13

    # r12 = n * sizeof(double), the row stride in bytes.
    # r13 = largest multiple of 32 not exceeding n * 8.
    movq    %rdi, %r12
    shlq    $3, %r12
    movq    %r12, %r13
    andq    $-32, %r13

    # First computation: x1[i] += dot(A[i,:], y_1).
    movq    %r9, %rax              # Current matrix row.
    movq    %rdi, %r10             # Rows remaining.

.Lmvt_x1_row:
    vxorpd  %ymm0, %ymm0, %ymm0    # Four partial dot-product sums.
    xorl    %r11d, %r11d           # Byte offset within the row.

    testq   %r13, %r13
    jz      .Lmvt_x1_hsum

.Lmvt_x1_vector:
    vmovupd (%rax,%r11), %ymm1
    vmulpd  (%rcx,%r11), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r11
    cmpq    %r13, %r11
    jb      .Lmvt_x1_vector

.Lmvt_x1_hsum:
    # Reduce the four vector lanes to a scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero to three elements.
    cmpq    %r12, %r11
    jae     .Lmvt_x1_store

.Lmvt_x1_tail:
    vmovsd  (%rax,%r11), %xmm1
    vmulsd  (%rcx,%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r11
    cmpq    %r12, %r11
    jb      .Lmvt_x1_tail

.Lmvt_x1_store:
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq    %r12, %rax             # Next row of A.
    addq    $8, %rsi               # Next element of x1.
    decq    %r10
    jnz     .Lmvt_x1_row

    # Second computation: x2[i] += sum_j A[j][i] * y_2[j].
    # Process four columns at once, keeping their sums in ymm0.
    xorl    %r11d, %r11d           # Column byte offset.
    testq   %r13, %r13
    jz      .Lmvt_x2_tail_test

.Lmvt_x2_vector_outer:
    leaq    (%r9,%r11), %rax       # &A[0][current_column]
    movq    %r8, %rcx              # Current element of y_2.
    movq    %rdi, %r10             # Matrix rows remaining.
    vmovupd (%rdx,%r11), %ymm0     # Start with the old x2 values.

.Lmvt_x2_vector_rows:
    vbroadcastsd (%rcx), %ymm2
    vmovupd (%rax), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    %r12, %rax             # Same columns in the next row.
    addq    $8, %rcx
    decq    %r10
    jnz     .Lmvt_x2_vector_rows

    vmovupd %ymm0, (%rdx,%r11)
    addq    $32, %r11
    cmpq    %r13, %r11
    jb      .Lmvt_x2_vector_outer

.Lmvt_x2_tail_test:
    cmpq    %r12, %r11
    jae     .Lmvt_done

    # Handle each remaining column scalar.
.Lmvt_x2_tail_column:
    leaq    (%r9,%r11), %rax
    movq    %r8, %rcx
    movq    %rdi, %r10
    vmovsd  (%rdx,%r11), %xmm0

.Lmvt_x2_tail_rows:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    %r12, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lmvt_x2_tail_rows

    vmovsd  %xmm0, (%rdx,%r11)
    addq    $8, %r11
    cmpq    %r12, %r11
    jb      .Lmvt_x2_tail_column

.Lmvt_done:
    vzeroupper
    popq    %r13
    popq    %r12
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
