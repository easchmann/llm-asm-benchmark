    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp

    # Stack layout (after subq):
    #  0 ni |  8 nj | 16 nk | 24 nl
    # 32 alpha | 40 beta
    # 48 tmp | 56 A | 64 B | 72 C | 80 D
    # Incoming stack args: 144 B, 152 C, 160 D
    movq    %rdi,  0(%rsp)
    movq    %rsi,  8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movsd   %xmm0, 32(%rsp)
    movsd   %xmm1, 40(%rsp)
    movq    %r8,  48(%rsp)
    movq    %r9,  56(%rsp)
    movq    144(%rsp), %rax
    movq    %rax, 64(%rsp)
    movq    152(%rsp), %rax
    movq    %rax, 72(%rsp)
    movq    160(%rsp), %rax
    movq    %rax, 80(%rsp)

    # ---------- Phase 1: tmp = alpha * A * B ----------
    xorq    %r12, %r12
.L_i1:
    movq    0(%rsp), %rax
    cmpq    %rax, %r12
    jge     .L_p1_end

    # r15 = &tmp[i][0]
    movq    %r12, %rax
    imulq   8(%rsp), %rax
    movq    48(%rsp), %r15
    leaq    (%r15, %rax, 8), %r15

    # rbp = &A[i][0]
    movq    %r12, %rax
    imulq   16(%rsp), %rax
    movq    56(%rsp), %rbp
    leaq    (%rbp, %rax, 8), %rbp

    # Zero tmp row
    vpxor   %ymm0, %ymm0, %ymm0
    xorq    %r14, %r14
.L_zero_v:
    movq    8(%rsp), %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .L_zero_s
    vmovupd %ymm0, (%r15, %r14, 8)
    addq    $4, %r14
    jmp     .L_zero_v
.L_zero_s:
    xorpd   %xmm0, %xmm0
.L_zero_s_loop:
    movq    8(%rsp), %rax
    cmpq    %rax, %r14
    jge     .L_zero_end
    movsd   %xmm0, (%r15, %r14, 8)
    incq    %r14
    jmp     .L_zero_s_loop
.L_zero_end:

    # k loop: tmp_row += A[i][k] * B[k][:]
    xorq    %r13, %r13
.L_k1:
    movq    16(%rsp), %rax
    cmpq    %rax, %r13
    jge     .L_k1_end

    movsd   0(%rbp), %xmm4
    addq    $8, %rbp
    vbroadcastsd %xmm4, %ymm2

    # rbx = &B[k][0]
    movq    %r13, %rax
    imulq   8(%rsp), %rax
    movq    64(%rsp), %rbx
    leaq    (%rbx, %rax, 8), %rbx

    xorq    %r14, %r14
.L_kj_v:
    movq    8(%rsp), %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .L_kj_s
    vmovupd (%rbx, %r14, 8), %ymm1
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  (%r15, %r14, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%r15, %r14, 8)
    addq    $4, %r14
    jmp     .L_kj_v
.L_kj_s:
    movq    8(%rsp), %rax
    cmpq    %rax, %r14
    jge     .L_kj_done
    movsd   (%rbx, %r14, 8), %xmm1
    mulsd   %xmm4, %xmm1
    movsd   (%r15, %r14, 8), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r15, %r14, 8)
    incq    %r14
    jmp     .L_kj_s
.L_kj_done:

    incq    %r13
    jmp     .L_k1
.L_k1_end:

    # Multiply tmp row by alpha
    vbroadcastsd 32(%rsp), %ymm4
    xorq    %r14, %r14
.L_mul_v:
    movq    8(%rsp), %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .L_mul_s
    vmovupd (%r15, %r14, 8), %ymm1
    vmulpd  %ymm1, %ymm4, %ymm1
    vmovupd %ymm1, (%r15, %r14, 8)
    addq    $4, %r14
    jmp     .L_mul_v
.L_mul_s:
    movsd   32(%rsp), %xmm2
.L_mul_s_loop:
    movq    8(%rsp), %rax
    cmpq    %rax, %r14
    jge     .L_mul_end
    movsd   (%r15, %r14, 8), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, (%r15, %r14, 8)
    incq    %r14
    jmp     .L_mul_s_loop
.L_mul_end:

    incq    %r12
    jmp     .L_i1
.L_p1_end:

    # ---------- Phase 2: D = tmp * C + beta * D ----------
    vbroadcastsd 40(%rsp), %ymm7
    movsd   40(%rsp), %xmm6
    movq    24(%rsp), %rdx
    shlq    $3, %rdx                # rdx = nl * 8

    xorq    %r12, %r12
.L_i2:
    movq    0(%rsp), %rax
    cmpq    %rax, %r12
    jge     .L_done

    # r15 = &D[i][0]
    movq    %r12, %rax
    imulq   24(%rsp), %rax
    movq    80(%rsp), %r15
    leaq    (%r15, %rax, 8), %r15

    # rbp = &tmp[i][0]
    movq    %r12, %rax
    imulq   8(%rsp), %rax
    movq    48(%rsp), %rbp
    leaq    (%rbp, %rax, 8), %rbp

    xorq    %r14, %r14
.L_l2_v:
    movq    24(%rsp), %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .L_l2_s

    # acc = beta * D[i][l..l+3]
    vmovupd (%r15, %r14, 8), %ymm0
    vmulpd  %ymm0, %ymm7, %ymm0

    xorq    %r13, %r13
    movq    72(%rsp), %rbx
.L_accj_v:
    movq    8(%rsp), %rax
    cmpq    %rax, %r13
    jge     .L_accj_v_end

    movsd   0(%rbp, %r13, 8), %xmm4
    vbroadcastsd %xmm4, %ymm2

    vmovupd (%rbx, %r14, 8), %ymm1
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    addq    %rdx, %rbx
    incq    %r13
    jmp     .L_accj_v
.L_accj_v_end:

    vmovupd %ymm0, (%r15, %r14, 8)

    addq    $4, %r14
    jmp     .L_l2_v

.L_l2_s:
    movq    24(%rsp), %rax
    cmpq    %rax, %r14
    jge     .L_l2_done

    # acc = beta * D[i][l]
    movsd   (%r15, %r14, 8), %xmm0
    mulsd   %xmm6, %xmm0

    xorq    %r13, %r13
    movq    72(%rsp), %rbx
.L_accj_s:
    movq    8(%rsp), %rax
    cmpq    %rax, %r13
    jge     .L_accj_s_end

    movsd   0(%rbp, %r13, 8), %xmm3
    movsd   (%rbx, %r14, 8), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    addq    %rdx, %rbx
    incq    %r13
    jmp     .L_accj_s
.L_accj_s_end:

    movsd   %xmm0, (%r15, %r14, 8)

    incq    %r14
    jmp     .L_l2_s

.L_l2_done:
    incq    %r12
    jmp     .L_i2

.L_done:
    vzeroupper
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
