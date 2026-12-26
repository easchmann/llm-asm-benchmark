    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # args:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8  = tmp
    # r9  = A
    # 16(%rbp) = B
    # 24(%rbp) = C
    # 32(%rbp) = D

    movq    %rdi, %r14        # ni
    movq    %rsi, %r15        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl

    vbroadcastsd  %xmm0, %ymm6   # alpha in ymm6
    vbroadcastsd  %xmm1, %ymm7   # beta in ymm7

    movq    16(%rbp), %r11    # B
    movq    24(%rbp), %r10    # C
    movq    32(%rbp), %r9     # D

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    # tmp is ni x nj, row-major
    # ------------------------------------------------------------------
    xorq    %rsi, %rsi        # i = 0
.L_loop_i1:
    cmpq    %r14, %rsi
    jge     .L_end_i1

    xorq    %rdi, %rdi        # j = 0
.L_loop_j1:
    cmpq    %r15, %rdi
    jge     .L_end_j1

    # compute sum over k
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0 (scalar)
    xorq    %rax, %rax        # k = 0

.L_loop_k1:
    cmpq    %r12, %rax
    jge     .L_end_k1

    # load A[i*nk + k]
    movq    %rsi, %rbx
    imulq   %r12, %rbx
    addq    %rax, %rbx
    vmovsd  (%r9,%rbx,8), %xmm1

    # load B[k*nj + j]
    movq    %rax, %rbx
    imulq   %r15, %rbx
    addq    %rdi, %rbx
    vmovsd  (%r11,%rbx,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rax
    jmp     .L_loop_k1
.L_end_k1:

    vmulsd  %xmm6, %xmm0, %xmm0   # scale by alpha

    # store tmp[i*nj + j]
    movq    %rsi, %rbx
    imulq   %r15, %rbx
    addq    %rdi, %rbx
    vmovsd  %xmm0, (%r8,%rbx,8)

    incq    %rdi
    jmp     .L_loop_j1
.L_end_j1:

    incq    %rsi
    jmp     .L_loop_i1
.L_end_i1:

    # ------------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # D is ni x nl
    # ------------------------------------------------------------------
    xorq    %rsi, %rsi        # i = 0
.L_loop_i2:
    cmpq    %r14, %rsi
    jge     .L_end_i2

    xorq    %rdi, %rdi        # j = 0
.L_loop_j2:
    cmpq    %r13, %rdi
    jge     .L_end_j2

    # load D[i*nl + j]
    movq    %rsi, %rbx
    imulq   %r13, %rbx
    addq    %rdi, %rbx
    vmovsd  (%r9,%rbx,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0   # scale by beta

    xorq    %rax, %rax        # k = 0
.L_loop_k2:
    cmpq    %r15, %rax
    jge     .L_end_k2

    # load tmp[i*nj + k]
    movq    %rsi, %rbx
    imulq   %r15, %rbx
    addq    %rax, %rbx
    vmovsd  (%r8,%rbx,8), %xmm1

    # load C[k*nl + j]
    movq    %rax, %rbx
    imulq   %r13, %rbx
    addq    %rdi, %rbx
    vmovsd  (%r10,%rbx,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rax
    jmp     .L_loop_k2
.L_end_k2:

    # store D[i*nl + j]
    movq    %rsi, %rbx
    imulq   %r13, %rbx
    addq    %rdi, %rbx
    vmovsd  %xmm0, (%r9,%rbx,8)

    incq    %rdi
    jmp     .L_loop_j2
.L_end_j2:

    incq    %rsi
    jmp     .L_loop_i2
.L_end_i2:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm2, .-mm2
