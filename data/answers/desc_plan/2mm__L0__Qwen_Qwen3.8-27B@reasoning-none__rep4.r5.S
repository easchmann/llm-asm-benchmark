.file   "mm2.s"
    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl

    movsd   %xmm0, %xmm7      # alpha
    movsd   %xmm1, %xmm6      # beta

    movq    %r8, %r10         # tmp
    movq    %r9, %r9          # A
    movq    8(%rsp+8), %r11   # B
    movq    16(%rsp+8), %rax  # C
    movq    24(%rsp+8), %rbx  # D

    # ==================== Phase 1: tmp = alpha * A * B ====================
    xorq    %rdi, %rdi        # i = 0
.Lp1_i:
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    leaq    (%r9, %rcx, 8), %r8   # r8 = A_row

    movq    %rdi, %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx, 8), %rsi # rsi = tmp_row

    xorq    %rdx, %rdx        # j = 0
.Lp1_j:
    xorq    %rcx, %rcx        # k = 0
    xorpd   %xmm0, %xmm0      # acc = 0
    leaq    (%r11, %rdx, 8), %rbp  # rbp = B_ptr = B + j*8
.Lp1_k:
    movsd   (%r8, %rcx, 8), %xmm1
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    leaq    (%rbp, %r13, 8), %rbp
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lp1_k

    movsd   %xmm0, (%rsi, %rdx, 8)

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lp1_j

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Lp1_i

    # ==================== Phase 2: D = beta * D + tmp * C ====================
    movq    16(%rsp+8), %rax    # C
    movq    24(%rsp+8), %rbx    # D

    xorq    %rdi, %rdi        # i = 0
.Lp2_i:
    movq    %rdi, %rcx
    imulq   %r15, %rcx
    leaq    (%rbx, %rcx, 8), %r8   # r8 = D_row

    movq    %rdi, %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx, 8), %rsi  # rsi = tmp_row

    xorq    %rdx, %rdx        # j = 0 (over nl)
.Lp2_j:
    movsd   (%r8, %rdx, 8), %xmm0
    mulsd   %xmm6, %xmm0

    xorq    %rcx, %rcx        # k = 0 (over nj)
    leaq    (%rax, %rdx, 8), %rbp  # rbp = C_ptr = C + j*8
.Lp2_k:
    movsd   (%rsi, %rcx, 8), %xmm1
    movsd   (%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    leaq    (%rbp, %r15, 8), %rbp
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lp2_k

    movsd   %xmm0, (%r8, %rdx, 8)

    incq    %rdx
    cmpq    %r15, %rdx
    jl      .Lp2_j

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Lp2_i

    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
