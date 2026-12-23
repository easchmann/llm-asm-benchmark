    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save arguments
    movq    %rdi, %r15              # n
    movq    %rdx, %rbx              # A
    movq    %rcx, %rdx              # u1
    movq    %r8,  %rcx              # v1
    movq    %r9,  %r8               # u2
    movq    16(%rbp), %r9           # v2
    movq    24(%rbp), %r10          # w
    movq    32(%rbp), %r11          # x
    movq    40(%rbp), %r12          # y
    movq    48(%rbp), %r13          # z
    
    # Save alpha and beta in callee-saved registers (xmm6-xmm15 are callee-saved)
    vmovsd  %xmm0, %xmm6            # alpha
    vmovsd  %xmm1, %xmm7            # beta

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
    vmovsd  (%r9,%rsi,8), %xmm13    # v2[j]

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
    vmovsd  (%r12,%rsi,8), %xmm12   # y[j]
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    incq    %rsi
    jmp     .Lx_inner
.Lend_x_inner:

    vmulsd  %xmm7, %xmm10, %xmm10   # beta * sum
    vmovsd  (%r13,%rdi,8), %xmm11   # z[i]
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  (%r11,%rdi,8), %xmm12   # x[i]
    vaddsd  %xmm12, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%rdi,8)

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
    vmovsd  (%r11,%rsi,8), %xmm12   # x[j]
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    incq    %rsi
    jmp     .Lw_inner
.Lend_w_inner:

    vmulsd  %xmm6, %xmm10, %xmm10   # alpha * sum
    vmovsd  (%r10,%rdi,8), %xmm11   # w[i]
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r10,%rdi,8)

    incq    %rdi
    jmp     .Lw_loop
.Lend_w_loop:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
