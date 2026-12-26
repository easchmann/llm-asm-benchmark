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
    subq    $16, %rsp               # store alpha, beta on stack

    movsd   %xmm0, (%rsp)           # alpha
    movsd   %xmm1, 8(%rsp)          # beta

    # Load sizes
    movq    %rdi, %r10              # ni
    movq    %rsi, %r11              # nj
    movq    %rdx, %r12              # nk
    movq    %rcx, %r13              # nl

    # Load pointers (stack args live at rbp+16,24,32,40,48)
    movq    16(%rbp), %r14          # tmp
    movq    24(%rbp), %rbx          # A
    movq    32(%rbp), %r15          # B
    movq    48(%rbp), %rsi          # D
    movq    40(%rbp), %rbp          # C   (now rbp can be used as normal reg)

    # ------------------------------------------------------------
    # Step 1: tmp = alpha * (A * B)
    # ------------------------------------------------------------
    xorq    %r8, %r8                # i = 0

.L1_i_loop:
    cmpq    %r10, %r8
    jge     .L1_i_done

    xorq    %r9, %r9                # j = 0
.L1_j_loop:
    cmpq    %r11, %r9
    jge     .L1_j_done

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    xorq    %rcx, %rcx              # k = 0
.L1_k_loop:
    cmpq    %r12, %rcx
    jge     .L1_k_done

    # a = A[i][k] = A[(i*nk + k)]
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %rdi
    vmovsd  (%rdi), %xmm1

    # b = B[k][j] = B[(k*nj + j)]
    movq    %rcx, %rax
    imulq   %r11, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %rdi
    vmovsd  (%rdi), %xmm2

    # sum += a*b
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rcx
    jmp     .L1_k_loop
.L1_k_done:

    # sum = alpha * sum
    vmovsd  (%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0

    # tmp[i][j] = tmp[(i*nj + j)] = sum
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rdi
    vmovsd  %xmm0, (%rdi)

    incq    %r9
    jmp     .L1_j_loop
.L1_j_done:

    incq    %r8
    jmp     .L1_i_loop
.L1_i_done:

    # ------------------------------------------------------------
    # Step 2: D = beta*D + tmp * C
    # ------------------------------------------------------------
    xorq    %r8, %r8                # i = 0

.L2_i_loop:
    cmpq    %r10, %r8
    jge     .L2_i_done

    xorq    %r9, %r9                # l = 0
.L2_l_loop:
    cmpq    %r13, %r9
    jge     .L2_l_done

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    xorq    %rcx, %rcx              # k = 0
.L2_k_loop:
    cmpq    %r11, %rcx
    jge     .L2_k_done

    # tmp[i][k] = tmp[(i*nj + k)]
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rdi
    vmovsd  (%rdi), %xmm1

    # C[k][l] = C[(k*nl + l)]
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %rdi
    vmovsd  (%rdi), %xmm2

    # sum += tmp[i][k] * C[k][l]
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rcx
    jmp     .L2_k_loop
.L2_k_done:

    # D[i][l] = beta * D[i][l] + sum
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%rsi,%rax), %rdi        # address of D[i][l]

    vmovsd  (%rdi), %xmm1            # D[i][l]
    vmovsd  8(%rsp), %xmm2           # beta
    vmulsd  %xmm1, %xmm2, %xmm1      # beta * D[i][l]
    vaddsd  %xmm1, %xmm0, %xmm0      # sum + beta*D[i][l]
    vmovsd  %xmm0, (%rdi)

    incq    %r9
    jmp     .L2_l_loop
.L2_l_done:

    incq    %r8
    jmp     .L2_i_loop
.L2_i_done:

    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
