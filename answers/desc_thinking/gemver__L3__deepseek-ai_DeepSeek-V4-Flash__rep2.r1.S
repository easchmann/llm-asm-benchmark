    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# Arguments:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = A
#   rcx = u1
#   r8  = v1
#   r9  = u2
#   [rsp+8]  = v2
#   [rsp+16] = w
#   [rsp+24] = x
#   [rsp+32] = y
#   [rsp+40] = z
#
# After push rbp: [rbp+16] = v2, [rbp+24] = w, [rbp+32] = x, [rbp+40] = y, [rbp+48] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack to 16 bytes (5 pushes = 40, +8 = 48, +8 sub = 56, total offset 56 from rsp)

    # Save arguments that are passed on the stack
    movq    16(%rbp), %r10     # v2
    movq    24(%rbp), %r11     # w
    movq    32(%rbp), %r12     # x
    movq    40(%rbp), %r13     # y
    movq    48(%rbp), %r14     # z

    # Save alpha and beta
    vmovapd %xmm0, %xmm8       # alpha
    vmovapd %xmm1, %xmm9       # beta

    # Save n and pointers to callee-saved registers
    movq    %rdi, %r15         # n
    movq    %rdx, %rbx         # A
    movq    %rcx, %rdx         # u1 (reuse rdx since we saved A in rbx)
    movq    %r8,  %rcx         # v1
    movq    %r9,  %r8          # u2

    # ------------------------------------------------------------------
    # Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    xorq    %rdi, %rdi         # i = 0
.Lrow_loop:
    cmpq    %r15, %rdi
    jge     .Lend_row_loop

    # Load u1[i], u2[i]
    vmovsd  (%rdx,%rdi,8), %xmm10    # u1[i]
    vmovsd  (%r8,%rdi,8), %xmm11     # u2[i]

    xorq    %rsi, %rsi         # j = 0
.Lcol_loop:
    cmpq    %r15, %rsi
    jge     .Lend_col_loop

    # address of A[i*n + j]
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    leaq    (%rbx,%rax,8), %r9       # &A[i*n + j]

    # v1[j], v2[j]
    vmovsd  (%rcx,%rsi,8), %xmm12    # v1[j]
    vmovsd  (%r10,%rsi,8), %xmm13    # v2[j]

    # t = u1[i]*v1[j] + u2[i]*v2[j]
    vmulsd  %xmm12, %xmm10, %xmm14   # u1[i]*v1[j]
    vmulsd  %xmm13, %xmm11, %xmm15   # u2[i]*v2[j]
    vaddsd  %xmm15, %xmm14, %xmm14   # sum

    # A[i*n + j] += t
    vmovsd  (%r9), %xmm0
    vaddsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    incq    %rsi
    jmp     .Lcol_loop
.Lend_col_loop:

    incq    %rdi
    jmp     .Lrow_loop
.Lend_row_loop:

    # ------------------------------------------------------------------
    # Step 2: x[i] += beta * (A^T y)[i] + z[i]
    #          (A^T y)[i] = sum_j A[j*n+i] * y[j]
    # ------------------------------------------------------------------
    xorq    %rdi, %rdi         # i = 0
.Lx_loop:
    cmpq    %r15, %rdi
    jge     .Lend_x_loop

    # Compute sum = sum_j A[j*n + i] * y[j]
    vxorpd  %xmm10, %xmm10, %xmm10   # sum = 0
    xorq    %rsi, %rsi         # j = 0
.Lx_inner:
    cmpq    %r15, %rsi
    jge     .Lend_x_inner

    # A[j*n + i]
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    leaq    (%rbx,%rax,8), %r9

    vmovsd  (%r9), %xmm11        # A[j*n + i]
    vmovsd  (%r13,%rsi,8), %xmm12 # y[j]
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    incq    %rsi
    jmp     .Lx_inner
.Lend_x_inner:

    # beta * sum
    vmulsd  %xmm9, %xmm10, %xmm10

    # + z[i]
    vmovsd  (%r14,%rdi,8), %xmm11   # z[i]
    vaddsd  %xmm11, %xmm10, %xmm10

    # + x[i]  (x pointer is in r12)
    vmovsd  (%r12,%rdi,8), %xmm12
    vaddsd  %xmm12, %xmm10, %xmm10
    vmovsd  %xmm10, (%r12,%rdi,8)

    incq    %rdi
    jmp     .Lx_loop
.Lend_x_loop:

    # ------------------------------------------------------------------
    # Step 3: w[i] += alpha * (A * x)[i]
    #          (A * x)[i] = sum_j A[i*n + j] * x[j]
    # ------------------------------------------------------------------
    xorq    %rdi, %rdi         # i = 0
.Lw_loop:
    cmpq    %r15, %rdi
    jge     .Lend_w_loop

    # Compute sum = sum_j A[i*n + j] * x[j]
    vxorpd  %xmm10, %xmm10, %xmm10   # sum = 0
    xorq    %rsi, %rsi         # j = 0
.Lw_inner:
    cmpq    %r15, %rsi
    jge     .Lend_w_inner

    # A[i*n + j]
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    leaq    (%rbx,%rax,8), %r9

    vmovsd  (%r9), %xmm11        # A[i*n + j]
    vmovsd  (%r12,%rsi,8), %xmm12 # x[j]
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    incq    %rsi
    jmp     .Lw_inner
.Lend_w_inner:

    # alpha * sum
    vmulsd  %xmm8, %xmm10, %xmm10

    # + w[i]
    vmovsd  (%r11,%rdi,8), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%rdi,8)

    incq    %rdi
    jmp     .Lw_loop
.Lend_w_loop:

    # Restore registers and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
