    .text
    .globl atax
    .type atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    push   %rbp
    movq   %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # ------------------------------------------------------------
    # Step 1: tmp = A * x   (m x n)
    # tmp[i] = sum_j A[i*n + j] * x[j]
    # ------------------------------------------------------------
    xorq   %r10, %r10        # i = 0
.L_outer_tmp:
    cmpq   %rdi, %r10
    jge    .L_tmp_done

    # compute row pointer: A + i*n
    movq   %rsi, %r11
    imulq  %r10, %r11        # r11 = i * n
    leaq   (%rdx,%r11,8), %r12  # r12 = A + i*n*8 (row pointer)

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0
    xorq   %r13, %r13        # j = 0

.L_inner_tmp:
    cmpq   %rsi, %r13
    jge    .L_store_tmp

    vmovsd  (%r12,%r13,8), %xmm1
    vmulsd  (%rcx,%r13,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq   %r13
    jmp    .L_inner_tmp

.L_store_tmp:
    vmovsd  %xmm0, (%r9,%r10,8)   # tmp[i] = acc
    incq   %r10
    jmp    .L_outer_tmp

.L_tmp_done:
    # ------------------------------------------------------------
    # Step 2: y = A^T * tmp   (n x m)
    # y[j] = sum_i A[i*n + j] * tmp[i]
    # ------------------------------------------------------------
    xorq   %r14, %r14        # j = 0
.L_outer_y:
    cmpq   %rsi, %r14
    jge    .L_y_done

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0
    xorq   %r15, %r15        # i = 0

.L_inner_y:
    cmpq   %rdi, %r15
    jge    .L_store_y

    # A[i*n + j] = *(rdx + (i*n + j)*8)
    movq   %r15, %rax
    imulq  %rsi, %rax
    addq   %r14, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%r9,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq   %r15
    jmp    .L_inner_y

.L_store_y:
    vmovsd  %xmm0, (%r8,%r14,8)   # y[j] = acc
    incq   %r14
    jmp    .L_outer_y

.L_y_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size atax, .-atax
