    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2, double *w,
#             double *x, const double *y, const double *z)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta
    movsd   %xmm0, -8(%rbp)       # alpha
    movsd   %xmm1, -16(%rbp)      # beta

    # Assign registers:
    # rax = n
    # rbx = A
    # r12 = u1
    # r13 = v1
    # r14 = u2
    # r15 = v2
    # rcx = w pointer
    # rdx = x pointer
    # rsi = y pointer
    # rdi = z pointer
    # r10 = stride (8*n)

    movq    %rdi, %rax            # n
    movq    %rcx, %rbx            # A
    movq    %r8,  %r12            # u1
    movq    %r9,  %r13            # v1
    movq    16(%rbp), %r14        # u2
    movq    24(%rbp), %r15        # v2
    movq    32(%rbp), %rcx        # w
    movq    40(%rbp), %rdx        # x
    movq    48(%rbp), %rsi        # y
    movq    56(%rbp), %rdi        # z

    # stride = 8 * n
    movq    %rax, %r10
    shlq    $3, %r10

    # BLOCK 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %ecx, %ecx            # i = 0
.b1_outer:
    cmpq    %rax, %rcx
    jge     .b2_start
    movsd   (%r12,%rcx,8), %xmm0  # u1[i]
    movsd   (%r14,%rcx,8), %xmm1  # u2[i]
    movq    %rcx, %r8
    imulq   %r10, %r8
    leaq    (%rbx,%r8), %r8
    xorl    %edx, %edx            # j = 0
.b1_inner:
    cmpq    %rax, %rdx
    jge     .b1_next
    movsd   (%r13,%rdx,8), %xmm2
    movsd   (%r15,%rdx,8), %xmm3
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm0, (%r8,%rdx,8)
    incq    %rdx
    jmp     .b1_inner
.b1_next:
    incq    %rcx
    jmp     .b1_outer

    # BLOCK 2: x[i] += beta * sum_j(A[j*n+i] * y[j])
.b2_start:
    xorl    %ecx, %ecx            # i = 0
.b2_outer:
    cmpq    %rax, %rcx
    jge     .b3_start
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx            # j = 0
.b2_inner:
    cmpq    %rax, %rdx
    jge     .b2_next
    movq    %rdx, %r8
    imulq   %r10, %r8
    leaq    (%rbx,%r8,%rcx,8), %r8
    movsd   (%r8), %xmm1
    mulsd   (%rsi,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .b2_inner
.b2_next:
    mulsd   -16(%rbp), %xmm0
    addsd   %xmm0, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .b2_outer

    # BLOCK 3: x[i] += z[i]
.b3_start:
    xorl    %ecx, %ecx            # i = 0
.b3_outer:
    cmpq    %rax, %rcx
    jge     .b4_start
    addsd   (%rdi,%rcx,8), (%rdx,%rcx,8)
    incq    %rcx
    jmp     .b3_outer

    # BLOCK 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
.b4_start:
    xorl    %ecx, %ecx            # i = 0
.b4_outer:
    cmpq    %rax, %rcx
    jge     .done
    xorpd   %xmm0, %xmm0
    movq    %rcx, %r8
    imulq   %r10, %r8
    leaq    (%rbx,%r8), %r8
    xorl    %edx, %edx            # j = 0
.b4_inner:
    cmpq    %rax, %rdx
    jge     .b4_next
    movsd   (%r8,%rdx,8), %xmm1
    mulsd   (%rdx,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .b4_inner
.b4_next:
    mulsd   -8(%rbp), %xmm0
    addsd   %xmm0, (%rcx,%rcx,8)
    incq    %rcx
    jmp     .b4_outer

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    addq    $64, %rsp
    popq    %rbp
    ret
    .size gemver, .-gemver
