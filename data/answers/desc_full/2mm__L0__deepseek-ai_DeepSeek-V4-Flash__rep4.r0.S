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
    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0
    xorq    %rax, %rax        # k = 0

.L_loop_k1:
    cmpq    %r12, %rax
    jge     .L_end_k1

    # load A[i*nk + k]
    imulq   %r12, %rsi
    addq    %rax, %rsi
    vmovsd  (%r9,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    subq    %rax, %rsi
    idivq   %r12, %rsi       # restore rsi = i (ugh, slow but ok)

    # load B[k*nj + j]
    imulq   %r15, %rax
    addq    %rdi, %rax
    vmovsd  (%r11,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    subq    %rdi, %rax
    idivq   %r15, %rax       # restore rax = k

    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rax
    jmp     .L_loop_k1
.L_end_k1:

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulpd  %ymm6, %ymm0, %ymm0

    # store tmp[i*nj + j]
    imulq   %r15, %rsi
    addq    %rdi, %rsi
    vmovsd  %xmm0, (%r8,%rsi,8)
    subq    %rdi, %rsi
    idivq   %r15, %rsi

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
    imulq   %r13, %rsi
    addq    %rdi, %rsi
    vmovsd  (%r9,%rsi,8), %xmm0
    vmulpd  %ymm7, %ymm0, %ymm0

    xorq    %rax, %rax        # k = 0
.L_loop_k2:
    cmpq    %r15, %rax
    jge     .L_end_k2

    # load tmp[i*nj + k]
    imulq   %r15, %rsi
    addq    %rax, %rsi
    vmovsd  (%r8,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    subq    %rax, %rsi
    idivq   %r15, %rsi

    # load C[k*nl + j]
    imulq   %r13, %rax
    addq    %rdi, %rax
    vmovsd  (%r10,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    subq    %rdi, %rax
    idivq   %r13, %rax

    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rax
    jmp     .L_loop_k2
.L_end_k2:

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # store D[i*nl + j]
    subq    %rdi, %rsi
    idivq   %r13, %rsi
    imulq   %r13, %rsi
    addq    %rdi, %rsi
    vmovsd  %xmm0, (%r9,%rsi,8)
    subq    %rdi, %rsi
    idivq   %r13, %rsi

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
