    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Arguments (System V AMD64):
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r9  = v2
    #   8(%rsp) = w
    #   16(%rsp) = x
    #   24(%rsp) = y
    #   32(%rsp) = z

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # Stack offsets after 4 pushes: 40=w, 48=x, 56=y, 64=z

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %eax, %eax        # i = 0

.Lloop_i_p1:
    movslq  %eax, %r13        # r13 = i
    imulq   %rdi, %r13        # r13 = i*n
    leaq    (%rsi, %r13, 8), %rbp # rbp = &A[i*n]

    vmovsd  (%rdx, %rax, 8), %xmm8 # xmm8 = u1[i]
    vmovsd  (%r8,  %rax, 8), %xmm9 # xmm9 = u2[i]

    xorl    %ebx, %ebx        # j = 0

.Lloop_j_p1:
    cmpl    %edi, %ebx
    jge     .Lnext_i_p1

    movslq  %ebx, %r10        # r10 = j
    vmovsd  (%rcx, %r10, 8), %xmm10 # xmm10 = v1[j]
    vmulsd  %xmm8, %xmm10, %xmm10   # xmm10 = u1[i]*v1[j]
    vmovsd  (%r9,  %r10, 8), %xmm11 # xmm11 = v2[j]
    vmulsd  %xmm9, %xmm11, %xmm11   # xmm11 = u2[i]*v2[j]
    vaddsd  %xmm11, %xmm10, %xmm10  # xmm10 += u2[i]*v2[j]

    vaddsd  (%rbp, %r10, 8), %xmm10, %xmm11  # xmm11 = A[i][j] + sum
    vmovsd  %xmm11, (%rbp, %r10, 8)

    incl    %ebx
    jmp     .Lloop_j_p1

.Lnext_i_p1:
    incl    %eax
    cmpl    %edi, %eax
    jl      .Lloop_i_p1

    # Reload pointers: but first save n and A (rdi, rsi stay intact throughout).
    # Use stack for remaining pointers
    movq    40(%rsp), %rbx    # rbx = &w
    movq    48(%rsp), %r8     # r8 = &x
    movq    56(%rsp), %r9     # r9 = &y
    movq    64(%rsp), %r12    # r12 = &z

    # Phase 2 & 3: x[i] += beta * sum_j(A[j][i]*y[j]) + z[i]
    xorl    %eax, %eax        # i = 0

.Lphase2_3_loop:
    movslq  %eax, %r13        # r13 = i

    vxorpd  %xmm2, %xmm2, %xmm2  # sum = 0

    xorl    %ebx, %ebx        # j = 0

.Lphase2_3_inner:
    cmpl    %edi, %ebx
    jge     .Lphase2_3_update

    movslq  %ebx, %r10            # r10 = j
    imulq   %rdi, %r10            # r10 = j*n
    addq    %r13, %r10            # r10 = j*n + i

    vmovsd  (%rsi, %r10, 8), %xmm3  # xmm3 = A[j][i]
    vmulsd  (%r9, %rbx, 8), %xmm3, %xmm3 # xmm3 = A[j][i]*y[j]
    vaddsd  %xmm3, %xmm2, %xmm2    # sum += A[j][i]*y[j]

    incl    %ebx
    jmp     .Lphase2_3_inner

.Lphase2_3_update:
    vmulsd  %xmm1, %xmm2, %xmm2  # * beta
    vmovsd  (%r8, %r13, 8), %xmm3  # xmm3 = x[i]
    vaddsd  %xmm3, %xmm2, %xmm2    # + x[i]
    vaddsd  (%r12, %r13, 8), %xmm2, %xmm2 # + z[i]
    vmovsd  %xmm2, (%r8, %r13, 8)

    incl    %eax
    cmpl    %edi, %eax
    jl      .Lphase2_3_loop

    # Phase 4: w[i] += alpha * sum_j(A[i][j]*x[j])
    xorl    %eax, %eax        # i = 0

.Lphase4_loop_i:
    movslq  %eax, %r13        # r13 = i
    imulq   %rdi, %r13        # r13 = i*n

    vxorpd  %xmm2, %xmm2, %xmm2  # sum = 0

    xorl    %ebx, %ebx        # j = 0

.Lphase4_loop_j:
    cmpl    %edi, %ebx
    jge     .Lphase4_update_w

    movslq  %ebx, %r10            # r10 = j
    addq    %r13, %r10            # r10 = i*n + j

    vmovsd  (%rsi, %r10, 8), %xmm3  # xmm3 = A[i][j]
    vmulsd  (%r8, %rbx, 8), %xmm3, %xmm3 # xmm3 = A[i][j]*x[j]
    vaddsd  %xmm3, %xmm2, %xmm2    # sum += A[i][j]*x[j]

    incl    %ebx
    jmp     .Lphase4_loop_j

.Lphase4_update_w:
    vmulsd  %xmm0, %xmm2, %xmm2  # * alpha
    vmovsd  (%rbx, %rax, 8), %xmm3  # xmm3 = w[i]
    vaddsd  %xmm3, %xmm2, %xmm2    # + w[i]
    vmovsd  %xmm2, (%rbx, %rax, 8)

    incl    %eax
    cmpl    %edi, %eax
    jl      .Lphase4_loop_i

    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
