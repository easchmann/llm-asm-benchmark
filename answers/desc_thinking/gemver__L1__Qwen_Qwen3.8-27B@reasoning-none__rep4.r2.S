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

    subq    $96, %rsp
    
    # Local variables (all at negative offsets from rbp)
    # [rbp-8]  = n
    # [rbp-16] = A
    # [rbp-24] = u1
    # [rbp-32] = v1
    # [rbp-40] = u2
    # [rbp-48] = v2
    # [rbp-56] = w
    # [rbp-64] = x
    # [rbp-72] = y
    # [rbp-80] = z
    # [rbp-88] = alpha (double)
    # [rbp-96] = beta (double)
    
    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)
    movq    %r8,  -40(%rbp)
    movq    %r9,  -48(%rbp)
    movq    8(%rsp), -56(%rbp)    # w (stack slot 7th arg)
    movq    16(%rsp), -64(%rbp)   # x (stack slot 8th arg)
    movq    24(%rsp), -72(%rbp)   # y (stack slot 9th arg)
    movq    32(%rsp), -80(%rbp)   # z (stack slot 10th arg)
    movsd   %xmm0, -88(%rbp)      # alpha
    movsd   %xmm1, -96(%rbp)      # beta
    
    movq    -8(%rbp), %rbx   # rbx = n
    testq   %rbx, %rbx
    je      .L_end_phases

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %r10d, %r10d     # i = 0
.L_p1_i:
    cmpq    %rbx, %r10
    jge     .L_p1_done
    
    # Load u1[i], u2[i]
    leaq    (,%r10,8), %r11
    movsd   -24(%rbp,%r11), %xmm2    # xmm2 = u1[i]
    movsd   -40(%rbp,%r11), %xmm3    # xmm3 = u2[i]
    
    # A_row = A + i*n*8
    imulq   %rbx, %r10, %r11
    salq    $3, %r11
    leaq    -16(%rbp,%r11), %r11   # r11 = &A[i*n]
    
    xorl    %r12d, %r12d     # j = 0
.L_p1_j:
    cmpq    %rbx, %r12
    jge     .L_p1_j_done
    
    leaq    (,%r12,8), %r13
    movsd   -32(%rbp,%r13), %xmm4    # xmm4 = v1[j]
    movsd   -48(%rbp,%r13), %xmm5    # xmm5 = v2[j]
    
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm4, %xmm2   # xmm2 = u1[i]*v1[j]
    mulsd   %xmm5, %xmm3   # xmm3 = u2[i]*v2[j]
    addsd   %xmm3, %xmm2   # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # A[i*n+j] += xmm2
    addsd   %xmm2, (%r11,%r13)
    
    incq    %r12
    jmp     .L_p1_j
.L_p1_j_done:
    incq    %r10
    jmp     .L_p1_i
.L_p1_done:

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    movsd   -96(%rbp), %xmm2   # xmm2 = beta
    xorl    %r10d, %r10d       # i = 0
.L_p2_i:
    cmpq    %rbx, %r10
    jge     .L_p2_done
    
    # sum = sum_j A[j][i] * y[j]
    xorpd   %xmm3, %xmm3       # sum = 0
    xorl    %r12d, %r12d       # j = 0
.L_p2_j:
    cmpq    %rbx, %r12
    jge     .L_p2_j_done
    
    # A[j*n + i] = A + (j*n + i)*8
    imulq   %rbx, %r12, %r13
    addq    %r10, %r13
    salq    $3, %r13
    leaq    -16(%rbp,%r13), %r13   # &A[j*n+i]
    
    leaq    (,%r12,8), %r14
    movsd   -16(%rbp,%r13), %xmm4  # A[j][i]
    movsd   -72(%rbp,%r14), %xmm5  # y[j]
    mulsd   %xmm5, %xmm4           # A[j][i] * y[j]
    addsd   %xmm4, %xmm3           # accumulate
    
    incq    %r12
    jmp     .L_p2_j
.L_p2_j_done:
    mulsd   %xmm2, %xmm3           # beta * sum
    leaq    (,%r10,8), %r13
    movsd   -64(%rbp,%r13), %xmm4  # load x[i]
    addsd   %xmm3, %xmm4           # x[i] += ...
    movsd   %xmm4, -64(%rbp,%r13)  # store x[i]
    
    incq    %r10
    jmp     .L_p2_i
.L_p2_done:

    # Phase 3: x[i] += z[i]
    xorl    %r10d, %r10d
.L_p3_i:
    cmpq    %rbx, %r10
    jge     .L_p3_done
    
    leaq    (,%r10,8), %r11
    movsd   -80(%rbp,%r11), %xmm2   # z[i]
    movsd   -64(%rbp,%r11), %xmm3   # x[i]
    addsd   %xmm2, %xmm3            # x[i] += z[i]
    movsd   %xmm3, -64(%rbp,%r11)   # store x[i]
    
    incq    %r10
    jmp     .L_p3_i
.L_p3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movsd   -88(%rbp), %xmm2   # xmm2 = alpha
    xorl    %r10d, %r10d
.L_p4_i:
    cmpq    %rbx, %r10
    jge     .L_p4_done
    
    xorpd   %xmm3, %xmm3
    xorl    %r12d, %r12d
.L_p4_j:
    cmpq    %rbx, %r12
    jge     .L_p4_j_done
    
    # A[i*n+j]
    imulq   %rbx, %r10, %r13
    addq    %r12, %r13
    salq    $3, %r13
    leaq    -16(%rbp,%r13), %r13
    
    leaq    (,%r12,8), %r14
    movsd   -16(%rbp,%r13), %xmm4   # A[i][j]
    movsd   -64(%rbp,%r14), %xmm5   # x[j]
    mulsd   %xmm5, %xmm4            # A[i][j] * x[j]
    addsd   %xmm4, %xmm3            # accumulate
    
    incq    %r12
    jmp     .L_p4_j
.L_p4_j_done:
    mulsd   %xmm2, %xmm3            # alpha * sum
    leaq    (,%r10,8), %r11
    movsd   -56(%rbp,%r11), %xmm4   # load w[i]
    addsd   %xmm3, %xmm4            # w[i] += ...
    movsd   %xmm4, -56(%rbp,%r11)   # store w[i]
    
    incq    %r10
    jmp     .L_p4_i
.L_p4_done:

.L_end_phases:
    addq    $96, %rsp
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
