    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments in registers/stack
    movq    %rdi, %r15           # n
    movsd   %xmm0, -8(%rbp)      # alpha
    movsd   %xmm1, -16(%rbp)     # beta
    movq    %rdx, %r14           # A
    movq    %rcx, %r13           # u1
    movq    %r8, %r12            # v1
    movq    %r9, %rbx            # u2

    # Load remaining arguments from stack
    movq    16(%rbp), %rcx       # v2
    movq    24(%rbp), %rdx       # w
    movq    32(%rbp), %rsi       # x
    movq    40(%rbp), %rdi       # y
    movq    48(%rbp), %rax       # z

    # Save these in callee-saved area
    movq    %rcx, -24(%rbp)      # v2
    movq    %rdx, -32(%rbp)      # w
    movq    %rsi, -40(%rbp)      # x
    movq    %rdi, -48(%rbp)      # y
    movq    %rax, -56(%rbp)      # z

    # Part 1: Update A with outer products
    # A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]

    movq    %r15, %rcx
    imulq   %rcx, %rcx           # n^2
    testq   %rcx, %rcx
    jz      .Lpart2_done

    xorl    %eax, %eax           # i = 0
.Louter_i:
    movq    %rax, %r10
    imulq   %r15, %r10           # i*n

    movsd   (%r13,%rax,8), %xmm4     # u1[i]
    movsd   (%rbx,%rax,8), %xmm5     # u2[i]

    xorl    %r11d, %r11d         # j = 0
.Louter_j:
    # index = i*n + j
    leaq    (%r10,%r11), %rdx
    leaq    (%r14,%rdx,8), %rdx  # &A[i*n+j]

    movsd   (%r12,%r11,8), %xmm6     # v1[j]
    movsd   -24(%rbp), %xmm7
    movsd   (%r11,%r12,8), %xmm7     # v1[j]  (just to be safe)
    movsd   -24(%rbp), %xmm7         # v2[j]
    # Actually load v2[j] properly:
    movq    -24(%rbp), %rcx          # v2 pointer
    movsd   (%rcx,%r11,8), %xmm7     # v2[j]

    mulsd   %xmm4, %xmm6         # u1[i]*v1[j]
    mulsd   %xmm5, %xmm7         # u2[i]*v2[j]
    addsd   %xmm7, %xmm6         # u1[i]*v1[j] + u2[i]*v2[j]

    addsd   (%rdx), %xmm6
    movsd   %xmm6, (%rdx)

    incq    %r11
    cmpq    %r15, %r11
    jl      .Louter_j

    incq    %rax
    cmpq    %r15, %rax
    jl      .Louter_i

.Lpart2_done:

    # Part 2: Update x = x + beta * A^T * y + z
    # x[j] += beta * sum_i A[i,j]*y[i] + z[j]

    movq    %r15, %rcx
    testq   %rcx, %rcx
    jz      .Lpart3_done

    xorl    %eax, %eax           # j = 0
.Lx_j_loop:
    movsd   -16(%rbp), %xmm0     # beta
    xorpd   %xmm1, %xmm1         # sum = 0.0

    xorl    %r11d, %r11d         # i = 0
.Lx_i_loop:
    # sum += A[i*n+j] * y[i]
    movq    %r11, %r10
    imulq   %r15, %r10
    addq    %rax, %r10           # i*n + j
    movsd   (%r14,%r10,8), %xmm2 # A[i,j]
    movq    -48(%rbp), %rcx      # y
    movsd   (%rcx,%r11,8), %xmm3 # y[i]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r11
    cmpq    %r15, %r11
    jl      .Lx_i_loop

    mulsd   %xmm1, %xmm0         # beta * sum
    movq    -40(%rbp), %rcx      # x
    movsd   (%rcx,%rax,8), %xmm1 # current x[j]
    addsd   %xmm0, %xmm1         # + beta*sum
    movq    -56(%rbp), %rdx      # z
    addsd   (%rdx,%rax,8), %xmm1 # + z[j]
    movsd   %xmm1, (%rcx,%rax,8) # store x[j]

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lx_j_loop

.Lpart3_done:

    # Part 3: Update w = w + alpha * A * x
    # w[i] += alpha * sum_j A[i,j]*x[j]

    movq    %r15, %rcx
    testq   %rcx, %rcx
    jz      .Ldone

    xorl    %eax, %eax           # i = 0
.Lw_i_loop:
    movsd   -8(%rbp), %xmm0      # alpha
    xorpd   %xmm1, %xmm1         # sum = 0.0

    movq    %rax, %r10
    imulq   %r15, %r10           # i*n

    xorl    %r11d, %r11d         # j = 0
.Lw_j_loop:
    # sum += A[i*n+j] * x[j]
    movq    %r10, %rdx
    addq    %r11, %rdx           # i*n + j
    movsd   (%r14,%rdx,8), %xmm2 # A[i,j]
    movq    -40(%rbp), %rcx      # x
    movsd   (%rcx,%r11,8), %xmm3 # x[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r11
    cmpq    %r15, %r11
    jl      .Lw_j_loop

    mulsd   %xmm1, %xmm0         # alpha * sum
    movq    -32(%rbp), %rcx      # w
    movsd   (%rcx,%rax,8), %xmm1 # current w[i]
    addsd   %xmm0, %xmm1         # + alpha*sum
    movsd   %xmm1, (%rcx,%rax,8) # store w[i]

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lw_i_loop

.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
