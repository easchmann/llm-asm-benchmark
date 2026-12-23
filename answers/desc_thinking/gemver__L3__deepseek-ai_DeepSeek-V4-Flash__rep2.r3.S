    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               # Align stack to 16 bytes + space for alpha/beta

    # Save arguments
    movq    %rdi, %r15              # n
    movq    %rdx, %rbx              # A
    movq    %rcx, %rdx              # u1
    movq    %r8,  %rcx              # v1
    movq    %r9,  %r8               # u2
    movq    16(%rbp), %r10          # v2
    movq    24(%rbp), %r11          # w
    movq    32(%rbp), %r12          # x
    movq    40(%rbp), %r13          # y
    movq    48(%rbp), %r14          # z

    # Save alpha and beta on stack
    vmovsd  %xmm0, -8(%rbp)         # alpha
    vmovsd  %xmm1, -16(%rbp)        # beta

    # ------------------------------------------------------------------
    # Step 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    xorq    %rdi, %rdi              # i = 0
.Lrow_loop:
    cmpq    %r15, %rdi
    jge     .Lend_row_loop

    vmovsd  (%rdx,%rdi,8), %xmm10   # u1[i]
    vmovsd  (%r8,%rdi,8), %xmm11    # u2[i]

    xorq    %rsi, %rsi              # j = 0
.Lcol_loop:
    cmpq    %r15, %rsi
    jge     .Lend_col_loop

    # Compute address of A[i*n + j] into rax
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    leaq    (%rbx,%rax,8), %rax

    vmovsd  (%rcx,%rsi,8), %xmm12   # v1[j]
    vmovsd  (%r10,%rsi,8), %xmm13   # v2[j]

    vmulsd  %xmm12, %xmm10, %xmm14  # u1[i]*v1[j]
    vmulsd  %xmm13, %xmm11, %xmm15  # u2[i]*v2[j]
    vaddsd  %xmm15, %xmm14, %xmm14  # sum

    vmovsd  (%rax), %xmm0
    vaddsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %rsi
    jmp     .Lcol_loop
.Lend_col_loop:

    incq    %rdi
    jmp     .Lrow_loop
.Lend_row_loop:

    # ------------------------------------------------------------------
    # Step 2: x[i] += beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j*n + i] * y[j]
    # ------------------------------------------------------------------
    xorq    %rdi, %rdi              # i = 0
.Lx_loop:
    cmpq    %r15, %rdi
    jge     .Lend_x_loop

    vxorpd  %xmm10, %xmm10, %xmm10  # sum = 0
    xorq    %rsi, %rsi              # j = 0
.Lx_inner:
    cmpq    %r15, %rsi
    jge     .Lend_x_inner

    # Address of A[j*n + i]
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    leaq    (%rbx,%rax,8), %rax

    vmovsd  (%rax), %xmm11          # A[j*n + i]
    vmovsd  (%r13,%rsi,8), %xmm12   # y[j]
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    incq    %rsi
    jmp     .Lx_inner
.Lend_x_inner:

    vmovsd  -16(%rbp), %xmm9        # beta
    vmulsd  %xmm9, %xmm10, %xmm10   # beta * sum
    vmovsd  (%r14,%rdi,8), %xmm11   # z[i]
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  (%r12,%rdi,8), %xmm12   # x[i]
    vaddsd  %xmm12, %xmm10, %xmm10
    vmovsd  %xmm10, (%r12,%rdi,8)

    incq    %rdi
    jmp     .Lx_loop
.Lend_x_loop:

    # ------------------------------------------------------------------
    # Step 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_j A[i*n + j] * x[j]
    # ------------------------------------------------------------------
    xorq    %rdi, %rdi              # i = 0
.Lw_loop:
    cmpq    %r15, %rdi
    jge     .Lend_w_loop

    vxorpd  %xmm10, %xmm10, %xmm10  # sum = 0
    xorq    %rsi, %rsi              # j = 0
.Lw_inner:
    cmpq    %r15, %rsi
    jge     .Lend_w_inner

    # Address of A[i*n + j]
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    leaq    (%rbx,%rax,8), %rax

    vmovsd  (%rax), %xmm11          # A[i*n + j]
    vmovsd  (%r12,%rsi,8), %xmm12   # x[j]
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    incq    %rsi
    jmp     .Lw_inner
.Lend_w_inner:

    vmovsd  -8(%rbp), %xmm8         # alpha
    vmulsd  %xmm8, %xmm10, %xmm10   # alpha * sum
    vmovsd  (%r11,%rdi,8), %xmm11   # w[i]
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%rdi,8)

    incq    %rdi
    jmp     .Lw_loop
.Lend_w_loop:

    # Epilogue
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
