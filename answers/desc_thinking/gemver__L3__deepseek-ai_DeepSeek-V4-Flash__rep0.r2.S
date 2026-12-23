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

    # Save arguments
    movq    %rdi, -8(%rbp)       # n
    movsd   %xmm0, -16(%rbp)     # alpha
    movsd   %xmm1, -24(%rbp)     # beta
    movq    %rdx, -32(%rbp)      # A
    movq    %rcx, -40(%rbp)      # u1
    movq    %r8, -48(%rbp)       # v1
    movq    %r9, -56(%rbp)       # u2
    
    # Load remaining stack arguments
    movq    16(%rbp), %rax       # v2
    movq    %rax, -64(%rbp)      # v2
    movq    24(%rbp), %rax       # w
    movq    %rax, %r12           # w
    movq    32(%rbp), %rax       # x
    movq    %rax, %r13           # x
    movq    40(%rbp), %rax       # y
    movq    %rax, %r14           # y
    movq    48(%rbp), %rax       # z
    movq    %rax, %r15           # z

    # Part 1: Update A with outer products
    # A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    -8(%rbp), %rcx       # n
    imulq   %rcx, %rcx           # n^2
    testq   %rcx, %rcx
    jz      .Lpart2_done

    xorl    %eax, %eax           # i = 0
.Louter_i:
    movq    %rax, %r10
    imulq   -8(%rbp), %r10       # i*n

    movq    -40(%rbp), %rsi      # u1
    movsd   (%rsi,%rax,8), %xmm4 # u1[i]
    movq    -56(%rbp), %rsi      # u2
    movsd   (%rsi,%rax,8), %xmm5 # u2[i]

    xorl    %r11d, %r11d         # j = 0
.Louter_j:
    # index = i*n + j
    leaq    (%r10,%r11), %rdx
    movq    -32(%rbp), %rsi      # A
    leaq    (%rsi,%rdx,8), %rdx  # &A[i*n+j]

    movq    -48(%rbp), %rsi      # v1
    movsd   (%rsi,%r11,8), %xmm6 # v1[j]
    movq    -64(%rbp), %rsi      # v2
    movsd   (%rsi,%r11,8), %xmm7 # v2[j]

    mulsd   %xmm4, %xmm6         # u1[i]*v1[j]
    mulsd   %xmm5, %xmm7         # u2[i]*v2[j]
    addsd   %xmm7, %xmm6         # u1[i]*v1[j] + u2[i]*v2[j]

    addsd   (%rdx), %xmm6
    movsd   %xmm6, (%rdx)

    incq    %r11
    cmpq    -8(%rbp), %r11
    jl      .Louter_j

    incq    %rax
    cmpq    -8(%rbp), %rax
    jl      .Louter_i

.Lpart2_done:

    # Part 2: Update x = x + beta * A^T * y + z
    # x[j] += beta * sum_i A[i,j]*y[i] + z[j]
    movq    -8(%rbp), %rcx
    testq   %rcx, %rcx
    jz      .Lpart3_done

    xorl    %eax, %eax           # j = 0
.Lx_j_loop:
    movsd   -24(%rbp), %xmm0     # beta
    xorpd   %xmm1, %xmm1         # sum = 0.0

    xorl    %r11d, %r11d         # i = 0
.Lx_i_loop:
    # sum += A[i*n+j] * y[i]
    movq    %r11, %r10
    imulq   -8(%rbp), %r10
    addq    %rax, %r10           # i*n + j
    movq    -32(%rbp), %rsi      # A
    movsd   (%rsi,%r10,8), %xmm2 # A[i,j]
    movsd   (%r14,%r11,8), %xmm3 # y[i]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r11
    cmpq    -8(%rbp), %r11
    jl      .Lx_i_loop

    mulsd   %xmm1, %xmm0         # beta * sum
    movsd   (%r13,%rax,8), %xmm1 # current x[j]
    addsd   %xmm0, %xmm1         # + beta*sum
    addsd   (%r15,%rax,8), %xmm1 # + z[j]
    movsd   %xmm1, (%r13,%rax,8) # store x[j]

    incq    %rax
    cmpq    -8(%rbp), %rax
    jl      .Lx_j_loop

.Lpart3_done:

    # Part 3: Update w = w + alpha * A * x
    # w[i] += alpha * sum_j A[i,j]*x[j]
    movq    -8(%rbp), %rcx
    testq   %rcx, %rcx
    jz      .Ldone

    xorl    %eax, %eax           # i = 0
.Lw_i_loop:
    movsd   -16(%rbp), %xmm0     # alpha
    xorpd   %xmm1, %xmm1         # sum = 0.0

    movq    %rax, %r10
    imulq   -8(%rbp), %r10       # i*n

    xorl    %r11d, %r11d         # j = 0
.Lw_j_loop:
    # sum += A[i*n+j] * x[j]
    movq    %r10, %rdx
    addq    %r11, %rdx           # i*n + j
    movq    -32(%rbp), %rsi      # A
    movsd   (%rsi,%rdx,8), %xmm2 # A[i,j]
    movsd   (%r13,%r11,8), %xmm3 # x[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %r11
    cmpq    -8(%rbp), %r11
    jl      .Lw_j_loop

    mulsd   %xmm1, %xmm0         # alpha * sum
    movsd   (%r12,%rax,8), %xmm1 # current w[i]
    addsd   %xmm0, %xmm1         # + alpha*sum
    movsd   %xmm1, (%r12,%rax,8) # store w[i]

    incq    %rax
    cmpq    -8(%rbp), %rax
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
