.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Arguments:
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # Stack: 8(%rbp) = w, 16(%rbp) = x, 24(%rbp) = y, 32(%rbp) = z

    movq    %rdi, %r10        # n
    movq    %rsi, %r11        # A
    movq    %rdx, %r12        # u1
    movq    %rcx, %r13        # v1
    movq    %r8, %r14         # u2
    movq    %r9, %r15         # v2
    movq    8(%rbp), %rbx     # w
    movq    16(%rbp), %rcx    # x
    movq    24(%rbp), %rdx    # y
    movq    32(%rbp), %rsi    # z

    # We'll keep n in %r9 (callee-saved) for outer loops
    movq    %r10, %r9

    # ------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq    %r8, %r8          # i = 0
.L1_outer:
    cmpq    %r9, %r8
    jge     .L1_done

    movsd   (%r12,%r8,8), %xmm2   # u1[i]
    movsd   (%r14,%r8,8), %xmm3   # u2[i]

    xorq    %r10, %r10        # j = 0
.L1_inner:
    cmpq    %r9, %r10
    jge     .L1_inner_done

    movq    %r8, %rax
    imulq   %r9, %rax
    addq    %r10, %rax
    salq    $3, %rax
    addq    %r11, %rax        # addr = A + (i*n + j)*8

    movsd   (%rax), %xmm4
    movsd   (%r13,%r10,8), %xmm5   # v1[j]
    movsd   (%r15,%r10,8), %xmm6   # v2[j]

    mulsd   %xmm2, %xmm5      # u1[i]*v1[j]
    mulsd   %xmm3, %xmm6      # u2[i]*v2[j]
    addsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%rax)

    incq    %r10
    jmp     .L1_inner
.L1_inner_done:
    incq    %r8
    jmp     .L1_outer
.L1_done:

    # ------------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]
    # ------------------------------------------------------------
    # Instead of recomputing columns, we'll transpose access:
    # for i: sum_j A[j*n + i] * y[j]
    xorq    %r8, %r8          # i = 0
.L2_outer:
    cmpq    %r9, %r8
    jge     .L2_done

    xorpd   %xmm4, %xmm4      # sum = 0.0
    xorq    %r10, %r10        # j = 0
.L2_inner:
    cmpq    %r9, %r10
    jge     .L2_inner_done

    movq    %r10, %rax
    imulq   %r9, %rax
    addq    %r8, %rax
    salq    $3, %rax
    addq    %r11, %rax        # addr A[j*n + i]
    movsd   (%rax), %xmm5
    movsd   (%rdx,%r10,8), %xmm6   # y[j]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4

    incq    %r10
    jmp     .L2_inner
.L2_inner_done:
    # x[i] += beta * sum
    movsd   %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   (%rcx,%r8,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rcx,%r8,8)

    incq    %r8
    jmp     .L2_outer
.L2_done:

    # ------------------------------------------------------------
    # Step 3: x[i] += z[i]
    # ------------------------------------------------------------
    xorq    %r8, %r8
.L3_loop:
    cmpq    %r9, %r8
    jge     .L3_done
    movsd   (%rsi,%r8,8), %xmm2
    movsd   (%rcx,%r8,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rcx,%r8,8)
    incq    %r8
    jmp     .L3_loop
.L3_done:

    # ------------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ------------------------------------------------------------
    xorq    %r8, %r8          # i = 0
.L4_outer:
    cmpq    %r9, %r8
    jge     .L4_done

    xorpd   %xmm4, %xmm4      # sum = 0.0
    xorq    %r10, %r10        # j = 0
.L4_inner:
    cmpq    %r9, %r10
    jge     .L4_inner_done

    movq    %r8, %rax
    imulq   %r9, %rax
    addq    %r10, %rax
    salq    $3, %rax
    addq    %r11, %rax        # A[i*n + j]
    movsd   (%rax), %xmm5
    movsd   (%rcx,%r10,8), %xmm6   # x[j]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4

    incq    %r10
    jmp     .L4_inner
.L4_inner_done:
    # w[i] += alpha * sum
    movsd   %xmm4, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   (%rbx,%r8,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rbx,%r8,8)

    incq    %r8
    jmp     .L4_outer
.L4_done:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
