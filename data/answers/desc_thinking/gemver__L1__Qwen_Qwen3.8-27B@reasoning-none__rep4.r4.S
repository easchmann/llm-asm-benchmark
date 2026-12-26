    .globl gemver
    .text
    .p2align 4
    .type gemver, @function

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    subq    $16, %rsp

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta, rcx = A, r8 = u1, r9 = v1
    # Stack: [rbp+16]=u2, [rbp+24]=v2, [rbp+32]=w, [rbp+40]=x, [rbp+48]=y, [rbp+56]=z

    movq    %rdi, %rbx        # rbx = n
    testq   %rbx, %rbx
    je      .L_end

    # Load stack args
    movq    16(%rbp), %r10    # r10 = u2
    movq    24(%rbp), %r11    # r11 = v2
    movq    32(%rbp), %r12    # r12 = w
    movq    40(%rbp), %r13    # r13 = x
    movq    48(%rbp), %r14    # r14 = y
    movq    56(%rbp), %r15    # r15 = z

    # Save alpha and beta to stack
    movsd   %xmm0, 16(%rbp)
    movsd   %xmm1, 24(%rbp)

    # rcx = A, r8 = u1, r9 = v1
    # rbx = n

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %eax, %eax        # i = 0
.L_p1_i:
    cmpq    %rbx, %rax
    jge     .L_p1_done

    # Compute row offset for A: i * n * 8
    imulq   %rbx, %rax, %r15  # r15 = i * n
    salq    $3, %r15           # r15 = i * n * 8
    leaq    (%rcx,%r15), %r15  # r15 = &A[i][0]

    # Load u1[i], u2[i]
    leaq    (,%rax,8), %r11    # r11 = i*8
    movsd   (%r8,%r11), %xmm2  # xmm2 = u1[i]
    movsd   (%r10,%r11), %xmm3 # xmm3 = u2[i]

    # Loop over j
    xorl    %edx, %edx        # j = 0
.L_p1_j:
    cmpq    %rbx, %rdx
    jge     .L_p1_j_done

    # Load v1[j], v2[j]
    leaq    (,%rdx,8), %r11   # r11 = j*8
    movsd   (%r9,%r11), %xmm4  # xmm4 = v1[j]
    movsd   (%r10,%r11), %xmm5 # xmm5 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm4, %xmm2       # xmm2 = u1[i]*v1[j]
    mulsd   %xmm5, %xmm3       # xmm3 = u2[i]*v2[j]
    addsd   %xmm3, %xmm2       # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += xmm2
    leaq    (%r15,%r11), %r11  # r11 = &A[i*n+j]
    movsd   (%r11), %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm6, (%r11)

    incq    %rdx
    jmp     .L_p1_j
.L_p1_j_done:
    incq    %rax
    jmp     .L_p1_i
.L_p1_done:

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    movsd   24(%rbp), %xmm2   # xmm2 = beta
    xorl    %eax, %eax        # i = 0
.L_p2_i:
    cmpq    %rbx, %rax
    jge     .L_p2_done

    # sum = 0
    xorpd   %xmm3, %xmm3
    xorl    %edx, %edx        # j = 0
.L_p2_j:
    cmpq    %rbx, %rdx
    jge     .L_p2_j_done

    # A[j*n + i]
    imulq   %rbx, %rdx, %r15  # r15 = j*n
    addq    %rax, %r15        # r15 = j*n + i
    salq    $3, %r15          # r15 = (j*n+i)*8
    leaq    (%rcx,%r15), %r15 # r15 = &A[j][i]

    # y[j]
    leaq    (,%rdx,8), %r11   # r11 = j*8
    movsd   (%r14,%r11), %xmm4 # xmm4 = y[j]
    movsd   (%r15), %xmm5     # xmm5 = A[j][i]
    mulsd   %xmm4, %xmm5      # xmm5 = A[j][i] * y[j]
    addsd   %xmm5, %xmm3      # accumulate sum

    incq    %rdx
    jmp     .L_p2_j
.L_p2_j_done:
    mulsd   %xmm2, %xmm3      # xmm3 = beta * sum

    # x[i] += xmm3
    leaq    (,%rax,8), %r11   # r11 = i*8
    movsd   (%r13,%r11), %xmm4 # xmm4 = x[i]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r13,%r11)

    incq    %rax
    jmp     .L_p2_i
.L_p2_done:

    # Phase 3: x[i] += z[i]
    xorl    %eax, %eax
.L_p3_i:
    cmpq    %rbx, %rax
    jge     .L_p3_done

    leaq    (,%rax,8), %r11   # r11 = i*8
    movsd   (%r15,%r11), %xmm2 # xmm2 = z[i]
    movsd   (%r13,%r11), %xmm3 # xmm3 = x[i]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r13,%r11)

    incq    %rax
    jmp     .L_p3_i
.L_p3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movsd   16(%rbp), %xmm2   # xmm2 = alpha
    xorl    %eax, %eax
.L_p4_i:
    cmpq    %rbx, %rax
    jge     .L_p4_done

    # sum = 0
    xorpd   %xmm3, %xmm3
    xorl    %edx, %edx        # j = 0

    # A row base: A + i*n*8
    imulq   %rbx, %rax, %r15
    salq    $3, %r15
    leaq    (%rcx,%r15), %r15

.L_p4_j:
    cmpq    %rbx, %rdx
    jge     .L_p4_j_done

    # A[i*n+j]
    leaq    (,%rdx,8), %r11   # r11 = j*8
    movsd   (%r15,%r11), %xmm4 # xmm4 = A[i][j]
    movsd   (%r13,%r11), %xmm5 # xmm5 = x[j]
    mulsd   %xmm5, %xmm4      # xmm4 = A[i][j] * x[j]
    addsd   %xmm4, %xmm3      # accumulate sum

    incq    %rdx
    jmp     .L_p4_j
.L_p4_j_done:
    mulsd   %xmm2, %xmm3      # xmm3 = alpha * sum

    # w[i] += xmm3
    leaq    (,%rax,8), %r11   # r11 = i*8
    movsd   (%r12,%r11), %xmm4 # xmm4 = w[i]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r12,%r11)

    incq    %rax
    jmp     .L_p4_i
.L_p4_done:

.L_end:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
