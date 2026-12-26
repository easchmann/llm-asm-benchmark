.text
.globl atax
.type atax, @function
atax:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save arguments into callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8,  %rbx          # y
    movq    %r9,  %rbp          # tmp

    # Phase 1: tmp = A * x
    movq    %r14, %r10          # curA = A
    movq    %rbp, %r11          # tmp_ptr = tmp
    movq    %r12, %r8           # row counter = m

.L_row_loop1:
    # Compute dot product of current row with x
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator = 0
    movq    %r15, %rdx           # x_ptr = x
    xorl    %r9d, %r9d           # j = 0
    movq    %r13, %rsi           # n_remaining = n
    cmpq    $4, %rsi
    jb      .L_tail1_prep

.L_col_loop1:
    vmovupd (%r10,%r9,8), %ymm1  # A[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2  # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    subq    $4, %rsi
    cmpq    $4, %rsi
    jae     .L_col_loop1

.L_tail1_prep:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Handle remaining elements (0-3)
    testq   %rsi, %rsi
    jz      .L_store_tmp1

.L_tail1_loop:
    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    decq    %rsi
    jnz     .L_tail1_loop

.L_store_tmp1:
    vmovsd  %xmm0, (%r11)        # tmp[i] = dot product
    leaq    (%r10,%r13,8), %r10  # curA += n*8
    addq    $8, %r11             # tmp_ptr++
    decq    %r8
    jnz     .L_row_loop1

    # Phase 2: y = A^T * tmp
    # Zero out y
    movq    %rbx, %rdi
    xorl    %eax, %eax
    movq    %r13, %rcx
    rep stosq                    # store n zero 8-byte values

    # Process each row
    movq    %r14, %r10           # curA = A
    movq    %rbp, %r11           # tmp_ptr = tmp
    movq    %r12, %r8            # row counter = m

.L_row_loop2:
    vmovsd  (%r11), %xmm0        # tmp[i]
    vbroadcastsd %xmm0, %ymm0    # broadcast to 4 lanes
    xorl    %r9d, %r9d           # j = 0
    movq    %r13, %rsi           # n_remaining
    cmpq    $4, %rsi
    jb      .L_tail2_prep

.L_col_loop2:
    vmovupd (%r10,%r9,8), %ymm1  # A row
    vmovupd (%rbx,%r9,8), %ymm2  # y[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1  # tmp[i] * A[i][j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2  # y += product
    vmovupd %ymm2, (%rbx,%r9,8)
    addq    $4, %r9
    subq    $4, %rsi
    cmpq    $4, %rsi
    jae     .L_col_loop2

.L_tail2_prep:
    testq   %rsi, %rsi
    jz      .L_row2_done

.L_tail2_loop:
    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%rbx,%r9,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r9,8)
    incq    %r9
    decq    %rsi
    jnz     .L_tail2_loop

.L_row2_done:
    leaq    (%r10,%r13,8), %r10  # curA += n*8
    addq    $8, %r11             # tmp_ptr++
    decq    %r8
    jnz     .L_row_loop2

    # Restore callee-saved registers
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
