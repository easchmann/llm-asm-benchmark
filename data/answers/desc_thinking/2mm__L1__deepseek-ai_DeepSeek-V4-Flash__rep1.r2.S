    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save dimensions
    movq    %rdi, %r8        # ni
    movq    %rsi, %r9        # nj
    movq    %rdx, %r10       # nk
    movq    %rcx, %r11       # nl

    # Save alpha and beta
    movsd   %xmm0, %xmm8     # alpha
    movsd   %xmm1, %xmm9     # beta

    # Load pointers from stack
    movq    16(%rbp), %r12   # tmp
    movq    24(%rbp), %r13   # A
    movq    32(%rbp), %r14   # B
    movq    40(%rbp), %r15   # C
    movq    48(%rbp), %rbx   # D

    # ---- Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] ----
    xorq    %rsi, %rsi       # i = 0
.L1_i_loop:
    xorq    %rdi, %rdi       # j = 0
.L1_j_loop:
    xorpd   %xmm0, %xmm0     # sum = 0.0
    xorq    %rcx, %rcx       # k = 0
.L1_k_loop:
    # A[i][k] at index i*nk + k
    movq    %rsi, %rax
    imulq   %r10, %rax       # i*nk
    addq    %rcx, %rax       # + k
    movsd   (%r13,%rax,8), %xmm1

    # B[k][j] at index k*nj + j
    movq    %rcx, %rax
    imulq   %r9, %rax        # k*nj
    addq    %rdi, %rax       # + j
    mulsd   (%r14,%rax,8), %xmm1

    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r10, %rcx
    jl      .L1_k_loop

    # tmp[i][j] = alpha * sum
    mulsd   %xmm8, %xmm0
    movq    %rsi, %rax
    imulq   %r9, %rax        # i*nj
    addq    %rdi, %rax       # + j
    movsd   %xmm0, (%r12,%rax,8)

    incq    %rdi
    cmpq    %r9, %rdi
    jl      .L1_j_loop
    incq    %rsi
    cmpq    %r8, %rsi
    jl      .L1_i_loop

    # ---- Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j] ----
    xorq    %rsi, %rsi       # i = 0
.L2_i_loop:
    xorq    %rdi, %rdi       # j = 0
.L2_j_loop:
    xorpd   %xmm0, %xmm0     # sum = 0.0
    xorq    %rcx, %rcx       # k = 0
.L2_k_loop:
    # tmp[i][k] at index i*nj + k
    movq    %rsi, %rax
    imulq   %r9, %rax        # i*nj
    addq    %rcx, %rax       # + k
    movsd   (%r12,%rax,8), %xmm1

    # C[k][j] at index k*nl + j
    movq    %rcx, %rax
    imulq   %r11, %rax       # k*nl
    addq    %rdi, %rax       # + j
    mulsd   (%r15,%rax,8), %xmm1

    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r9, %rcx
    jl      .L2_k_loop

    # D[i][j] index = i*nl + j
    movq    %rsi, %rax
    imulq   %r11, %rax       # i*nl
    addq    %rdi, %rax       # + j

    movsd   (%rbx,%rax,8), %xmm1
    mulsd   %xmm9, %xmm1     # beta * D[i][j]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%rax,8)

    incq    %rdi
    cmpq    %r11, %rdi
    jl      .L2_j_loop
    incq    %rsi
    cmpq    %r8, %rsi
    jl      .L2_i_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
