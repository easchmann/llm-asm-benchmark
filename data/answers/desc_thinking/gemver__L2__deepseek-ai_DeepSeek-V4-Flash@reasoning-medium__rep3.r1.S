.globl gemver
.text

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovapd %xmm0, %xmm8          # alpha
    vmovapd %xmm1, %xmm9          # beta

    movq    %rdi, %rbp            # n
    movq    %rdx, %rbx            # A
    movq    %rcx, %r12            # u1
    movq    %r8,  %r13            # v1
    movq    %r9,  %r14            # u2
    movq    56(%rsp), %r15        # v2

    # ------------------------------------------------------------------
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # ------------------------------------------------------------------
    xorl    %eax, %eax            # i = 0
.L1_row:
    cmpq    %rbp, %rax
    jge     .L1_done

    # row pointer = A + i * n * 8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    shlq    $3, %rdx
    leaq    (%rbx,%rdx), %r10

    # broadcast u1[i] and u2[i]
    vmovsd  (%r12,%rax,8), %xmm10
    vmovsd  (%r14,%rax,8), %xmm11
    vpermq  $0x00, %ymm10, %ymm10
    vpermq  $0x00, %ymm11, %ymm11

    xorl    %edx, %edx            # j = 0
.L1_inner:
    cmpq    %rbp, %rdx
    jge     .L1_next

    movq    %rbp, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L1_scalar

    # 4 elements at once
    vmovupd (%r13,%rdx,8), %ymm0  # v1[j..j+3]
    vmovupd (%r15,%rdx,8), %ymm1  # v2[j..j+3]
    vmulpd  %ymm10, %ymm0, %ymm0
    vmulpd  %ymm11, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%r10,%rdx,8), %ymm2  # A[i*n+j..j+3]
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_inner

.L1_scalar:
    vmovsd  (%r13,%rdx,8), %xmm0
    vmovsd  (%r15,%rdx,8), %xmm1
    vmulsd  %xmm10, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%r10,%rdx,8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rdx,8)

    incq    %rdx
    jmp     .L1_inner

.L1_next:
    incq    %rax
    jmp     .L1_row
.L1_done:

    # ------------------------------------------------------------------
    # Step 2: x = x + beta * A^T * y + z
    # ------------------------------------------------------------------
    movq    72(%rsp), %r12        # x
    movq    80(%rsp), %r13        # y
    movq    88(%rsp), %r14        # z

    xorl    %eax, %eax            # j = 0 (row of A)
.L2_row:
    cmpq    %rbp, %rax
    jge     .L2_add_z

    # row pointer = A + j * n * 8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    shlq    $3, %rdx
    leaq    (%rbx,%rdx), %r10

    # factor = beta * y[j], broadcast
    vmovsd  (%r13,%rax,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vpermq  $0x00, %ymm0, %ymm0

    xorl    %edx, %edx            # i = 0
.L2_inner:
    cmpq    %rbp, %rdx
    jge     .L2_next

    movq    %rbp, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L2_scalar

    # 4 elements at once
    vmovupd (%r10,%rdx,8), %ymm1  # A[j*n+i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r12,%rdx,8), %ymm2  # x[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdx,8)

    addq    $4, %rdx
    jmp     .L2_inner

.L2_scalar:
    vmovsd  (%r10,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r12,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rdx,8)

    incq    %rdx
    jmp     .L2_inner

.L2_next:
    incq    %rax
    jmp     .L2_row

.L2_add_z:
    xorl    %eax, %eax
.L2_z:
    cmpq    %rbp, %rax
    jge     .L2_done

    vmovsd  (%r14,%rax,8), %xmm0  # z[i]
    vmovsd  (%r12,%rax,8), %xmm1  # x[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rax,8)

    incq    %rax
    jmp     .L2_z
.L2_done:

    # ------------------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    # ------------------------------------------------------------------
    movq    64(%rsp), %r15        # w

    xorl    %eax, %eax            # i = 0
.L3_row:
    cmpq    %rbp, %rax
    jge     .L3_done

    # row pointer = A + i * n * 8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    shlq    $3, %rdx
    leaq    (%rbx,%rdx), %r10

    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0.0
    xorl    %edx, %edx            # j = 0
.L3_inner:
    cmpq    %rbp, %rdx
    jge     .L3_row_done

    vmovsd  (%r10,%rdx,8), %xmm1  # A[i*n+j]
    vmovsd  (%r12,%rdx,8), %xmm2  # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L3_inner

.L3_row_done:
    vmovsd  (%r15,%rax,8), %xmm1  # w[i]
    vmulsd  %xmm8, %xmm0, %xmm0   # alpha * sum
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rax,8)

    incq    %rax
    jmp     .L3_row
.L3_done:

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver

.section .note.GNU-stack,"",@progbits
