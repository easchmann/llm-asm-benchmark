    .text
    .globl gemver
    .type gemver, @function
gemver:
    # System V AMD64 arguments:
    #   rdi = n, xmm0 = alpha, xmm1 = beta
    #   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    #   8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack args now at 56(%rsp)=w, 64(%rsp)=x, 72(%rsp)=y, 80(%rsp)=z

    vmovsd  %xmm0, %xmm0, %xmm15   # save alpha
    vmovsd  %xmm1, %xmm1, %xmm14   # save beta

    # ---- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----
    xorl    %r14d, %r14d            # i = 0

.Lp1_i:
    movslq  %r14d, %rax
    imulq   %rdi, %rax             # rax = i*n
    leaq    (%rsi, %rax, 8), %r13  # r13 = &A[i][0]

    vmovsd  (%rdx, %r14, 8), %xmm8   # u1[i]
    vmovsd  (%r8,  %r14, 8), %xmm9   # u2[i]
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm9, %ymm9

    xorl    %r15d, %r15d            # j = 0

.Lp1_j:
    # Check if at least 4 remain
    movl    %edi, %eax
    subl    %r15d, %eax
    cmpl    $4, %eax
    jl      .Lp1_j_scalar

    vmovupd (%rcx, %r15, 8), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm10
    vmovupd (%r9,  %r15, 8), %ymm11
    vmulpd  %ymm9, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  (%r13, %r15, 8), %ymm10, %ymm11
    vmovupd %ymm11, (%r13, %r15, 8)
    addl    $4, %r15d
    jmp     .Lp1_j

.Lp1_j_scalar:
    cmpl    %edi, %r15d
    jge     .Lp1_j_done

    vmovsd  (%rcx, %r15, 8), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vmovsd  (%r9,  %r15, 8), %xmm11
    vmulsd  %xmm9, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vaddsd  (%r13, %r15, 8), %xmm10, %xmm11
    vmovsd  %xmm11, (%r13, %r15, 8)
    incl    %r15d
    jmp     .Lp1_j_scalar

.Lp1_j_done:
    incl    %r14d
    cmpl    %edi, %r14d
    jb      .Lp1_i

    # ---- Phase 2 && 3: x[i] += beta*sum_j(A[j][i]*y[j]) + z[i] ----
    movq    64(%rsp), %r13          # r13 = x
    movq    72(%rsp), %r14          # r14 = y
    movq    80(%rsp), %r15          # r15 = z

    xorl    %ebx, %ebx              # i = 0

.Lp2_i:
    movslq  %ebx, %rbp              # rbp = i

    # sum over j of A[j*n + i] * y[j]
    vxorpd  %xmm2, %xmm2, %xmm2     # sum = 0
    xorl    %r12d, %r12d            # j = 0

.Lp2_j:
    cmpl    %edi, %r12d
    jge     .Lp2_j_done

    movslq  %r12d, %rax
    imulq   %rdi, %rax              # rax = j*n
    addq    %rbp, %rax              # rax = j*n + i
    vmovsd  (%rsi, %rax, 8), %xmm3  # A[j][i]
    vmulsd  (%r14, %r12, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incl    %r12d
    jmp     .Lp2_j

.Lp2_j_done:
    vmulsd  %xmm14, %xmm2, %xmm2    # * beta
    vaddsd  (%r13, %rbp, 8), %xmm2, %xmm2  # + x[i]
    vaddsd  (%r15, %rbp, 8), %xmm2, %xmm2  # + z[i]
    vmovsd  %xmm2, (%r13, %rbp, 8)

    incl    %ebx
    cmpl    %edi, %ebx
    jb      .Lp2_i

    # ---- Phase 4: w[i] += alpha * sum_j(A[i][j]*x[j]) ----
    movq    56(%rsp), %r13          # r13 = w
    movq    64(%rsp), %r14          # r14 = x

    xorl    %ebx, %ebx              # i = 0

.Lp4_i:
    movslq  %ebx, %rbp
    imulq   %rdi, %rbp              # rbp = i*n
    leaq    (%rsi, %rbp, 8), %r12   # r12 = &A[i][0]

    vxorpd  %ymm2, %ymm2, %ymm2     # sum4 = 0
    xorl    %r15d, %r15d            # j = 0

.Lp4_j:
    movl    %edi, %eax
    subl    %r15d, %eax
    cmpl    $4, %eax
    jl      .Lp4_j_scalar

    vmovupd (%r12, %r15, 8), %ymm3
    vmovupd (%r14, %r15, 8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addl    $4, %r15d
    jmp     .Lp4_j

.Lp4_j_scalar:
    cmpl    %edi, %r15d
    jge     .Lp4_j_done

    vmovsd  (%r12, %r15, 8), %xmm3
    vmulsd  (%r14, %r15, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incl    %r15d
    jmp     .Lp4_j_scalar

.Lp4_j_done:
    # Horizontal sum of ymm2 -> scalar
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high half (elements 2,3)
    vaddpd  %xmm2, %xmm3, %xmm3     # xmm3 = [s0+s2, s1+s3]
    vhaddpd %xmm3, %xmm3, %xmm3     # xmm3 = [s0+s1+s2+s3, ...]
    vmovsd  %xmm3, %xmm3, %xmm6     # scalar sum

    vmulsd  %xmm15, %xmm6, %xmm6    # * alpha
    movslq  %ebx, %rax
    vaddsd  (%r13, %rax, 8), %xmm6, %xmm6  # + w[i]
    vmovsd  %xmm6, (%r13, %rax, 8)

    incl    %ebx
    cmpl    %edi, %ebx
    jb      .Lp4_i

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
