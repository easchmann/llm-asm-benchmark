    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)

gemver:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments - we need to preserve them
    # Since we'll use many registers, save to stack
    subq    $64, %rsp           # Allocate stack space for saved args

    movq    %rdi, (%rsp)        # n
    movsd   %xmm0, 8(%rsp)      # alpha
    movsd   %xmm1, 16(%rsp)     # beta
    movq    %rdx, 24(%rsp)      # A
    movq    %rcx, 32(%rsp)      # u1
    movq    %r8, 40(%rsp)       # v1
    movq    %r9, 48(%rsp)       # u2

    # Load remaining args from stack (after rbp+16)
    movq    16(%rbp), %rax      # v2
    movq    %rax, 56(%rsp)
    movq    24(%rbp), %rax      # w
    movq    %rax, 64(%rsp)
    movq    32(%rbp), %rax      # x
    movq    %rax, 72(%rsp)
    movq    40(%rbp), %rax      # y
    movq    %rax, 80(%rsp)
    movq    48(%rbp), %rax      # z
    movq    %rax, 88(%rsp)

    # n -> r15
    movq    %rdi, %r15

    # === Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===
    xorq    %rbx, %rbx          # i = 0
row_loop:
    cmpq    %r15, %rbx
    jge     done_row_loop

    # load u1[i], u2[i]
    movq    32(%rsp), %rax      # u1
    movsd   (%rax,%rbx,8), %xmm8   # u1[i]
    movq    48(%rsp), %rax      # u2
    movsd   (%rax,%rbx,8), %xmm9   # u2[i]

    xorq    %r12, %r12          # j = 0
col_loop:
    cmpq    %r15, %r12
    jge     done_col_loop

    # A + (i*n + j)*8
    movq    24(%rsp), %rdx     # A
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    leaq    (%rdx,%rax,8), %rdx  # address A[i][j]

    # v1[j], v2[j]
    movq    40(%rsp), %rax     # v1
    movsd   (%rax,%r12,8), %xmm10
    movq    56(%rsp), %rax     # v2
    movsd   (%rax,%r12,8), %xmm11

    # u1[i]*v1[j] + u2[i]*v2[j]
    movapd  %xmm8, %xmm0
    mulsd   %xmm10, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0

    # A[i][j] += ...
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)

    incq    %r12
    jmp     col_loop
done_col_loop:
    incq    %rbx
    jmp     row_loop
done_row_loop:

    # === Part 2: x[i] += beta * sum_j A[j][i]*y[j] + z[i] ===
    xorq    %rbx, %rbx          # i
x_update_loop:
    cmpq    %r15, %rbx
    jge     done_x_update_loop

    # sum_j = 0.0
    xorpd   %xmm14, %xmm14

    xorq    %r12, %r12          # j
jx_loop:
    cmpq    %r15, %r12
    jge     done_jx_loop

    # A[j][i] = A[j*n + i]
    movq    24(%rsp), %rdx     # A
    movq    %r12, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    movsd   (%rdx,%rax,8), %xmm0

    # y[j]
    movq    80(%rsp), %rcx     # y
    movsd   (%rcx,%r12,8), %xmm1

    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm14

    incq    %r12
    jmp     jx_loop
done_jx_loop:

    # beta * sum_j
    movsd   16(%rsp), %xmm13   # beta
    movapd  %xmm14, %xmm0
    mulsd   %xmm13, %xmm0

    # x[i] += beta*sum + z[i]
    movq    72(%rsp), %rdi     # x
    movsd   (%rdi,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0

    movq    88(%rsp), %rcx     # z
    addsd   (%rcx,%rbx,8), %xmm0

    movsd   %xmm0, (%rdi,%rbx,8)

    incq    %rbx
    jmp     x_update_loop
done_x_update_loop:

    # === Part 3: w[i] += alpha * sum_j A[i][j]*x[j] ===
    xorq    %rbx, %rbx          # i
w_update_loop:
    cmpq    %r15, %rbx
    jge     done_w_update_loop

    xorpd   %xmm14, %xmm14      # sum = 0.0

    xorq    %r12, %r12          # j
jw_loop:
    cmpq    %r15, %r12
    jge     done_jw_loop

    # A[i][j]
    movq    24(%rsp), %rdx     # A
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    movsd   (%rdx,%rax,8), %xmm0

    # x[j]
    movq    72(%rsp), %rcx     # x
    movsd   (%rcx,%r12,8), %xmm1

    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm14

    incq    %r12
    jmp     jw_loop
done_jw_loop:

    # alpha * sum
    movsd   8(%rsp), %xmm12    # alpha
    movapd  %xmm14, %xmm0
    mulsd   %xmm12, %xmm0

    # w[i] += alpha*sum
    movq    64(%rsp), %rdi     # w
    addsd   (%rdi,%rbx,8), %xmm0
    movsd   %xmm0, (%rdi,%rbx,8)

    incq    %rbx
    jmp     w_update_loop
done_w_update_loop:

    # cleanup
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
