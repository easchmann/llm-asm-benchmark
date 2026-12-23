.globl gemver
.text

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (after 6 pushes = 48 bytes)
    movq    8+48(%rsp), %r10   # w
    movq    16+48(%rsp), %r11  # x
    movq    24+48(%rsp), %r12  # y
    movq    32+48(%rsp), %r13  # z

    # Save n for later loops
    movq    %rdi, %rbp         # n

    # Compute n*8 for row stride
    movq    %rdi, %rax
    shlq    $3, %rax
    movq    %rax, %r15         # row_stride = n*8

    # ---------------------------------------------------------------
    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------------
    xorq    %r14, %r14         # i = 0
phase1_outer:
    cmpq    %rbp, %r14
    jae     phase1_done

    # Load u1[i], u2[i] as scalars
    leaq    (%rdx,%r14,8), %rax
    vmovsd  (%rax), %xmm8
    leaq    (%r8,%r14,8), %rax
    vmovsd  (%rax), %xmm9

    # Compute row start offset: i*n*8
    movq    %r14, %rax
    imulq   %r15, %rax         # i*n*8

    xorq    %rbx, %rbx         # j = 0

phase1_inner:
    cmpq    %rbp, %rbx
    jge     phase1_inner_done

    # index = i*n + j
    movq    %r14, %r9
    imulq   %rbp, %r9
    addq    %rbx, %r9
    shlq    $3, %r9

    # Load v1[j], v2[j]
    leaq    (%rcx,%rbx,8), %rax
    vmovsd  (%rax), %xmm2
    leaq    (%r8,%rbx,8), %rax
    vmovsd  (%rax), %xmm3

    # t1 = u1[i] * v1[j]
    vmulsd  %xmm8, %xmm2, %xmm4
    # t2 = u2[i] * v2[j]
    vmulsd  %xmm9, %xmm3, %xmm5
    # sum = t1 + t2
    vaddsd  %xmm4, %xmm5, %xmm4

    # A[index] += sum
    movq    %r9, %rax
    vmovsd  (%rsi,%rax), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rax)

    incq    %rbx
    jmp     phase1_inner

phase1_inner_done:
    incq    %r14
    jmp     phase1_outer

phase1_done:

    # ---------------------------------------------------------------
    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ---------------------------------------------------------------
    xorq    %r14, %r14         # i = 0
phase2_outer:
    cmpq    %rbp, %r14
    jae     phase2_done

    # x[i] initial
    leaq    (%r11,%r14,8), %rax
    vmovsd  (%rax), %xmm10

    xorq    %rbx, %rbx         # j = 0
phase2_inner:
    cmpq    %rbp, %rbx
    jge     phase2_inner_done

    # A[j*n + i]
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    vmovsd  (%rsi,%rax), %xmm2

    # y[j]
    leaq    (%r12,%rbx,8), %rax
    vmovsd  (%rax), %xmm3

    # beta * A * y
    vmulsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm10, %xmm10

    incq    %rbx
    jmp     phase2_inner

phase2_inner_done:
    leaq    (%r11,%r14,8), %rax
    vmovsd  %xmm10, (%rax)

    incq    %r14
    jmp     phase2_outer

phase2_done:

    # ---------------------------------------------------------------
    # Phase 3: x[i] += z[i]
    # ---------------------------------------------------------------
    xorq    %r14, %r14
phase3_loop:
    cmpq    %rbp, %r14
    jae     phase3_done

    leaq    (%r11,%r14,8), %rax
    vmovsd  (%rax), %xmm2
    leaq    (%r13,%r14,8), %rax
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    leaq    (%r11,%r14,8), %rax
    vmovsd  %xmm2, (%rax)

    incq    %r14
    jmp     phase3_loop

phase3_done:

    # ---------------------------------------------------------------
    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ---------------------------------------------------------------
    xorq    %r14, %r14         # i = 0
phase4_outer:
    cmpq    %rbp, %r14
    jae     phase4_done

    # w[i] initial
    leaq    (%r10,%r14,8), %rax
    vmovsd  (%rax), %xmm10

    # row start offset = i*n*8
    movq    %r14, %rax
    imulq   %r15, %rax

    xorq    %rbx, %rbx         # j = 0
phase4_inner:
    cmpq    %rbp, %rbx
    jge     phase4_inner_done

    # A[i*n+j] = A[row_ptr + j*8]
    movq    %rbx, %r9
    shlq    $3, %r9
    addq    %rax, %r9
    vmovsd  (%rsi,%r9), %xmm2

    # x[j]
    leaq    (%r11,%rbx,8), %r9
    vmovsd  (%r9), %xmm3

    # alpha * A * x
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm10, %xmm10

    incq    %rbx
    jmp     phase4_inner

phase4_inner_done:
    # Store w[i]
    leaq    (%r10,%r14,8), %rax
    vmovsd  %xmm10, (%rax)

    incq    %r14
    jmp     phase4_outer

phase4_done:

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
