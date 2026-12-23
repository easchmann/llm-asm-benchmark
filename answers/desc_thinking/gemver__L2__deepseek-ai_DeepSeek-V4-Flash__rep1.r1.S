    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    movq    %rdi, %r15        # n
    movsd   %xmm0, %xmm6      # alpha
    movsd   %xmm1, %xmm7      # beta

    movq    %rcx, %r12        # A
    movq    %r8, -8(%rbp)     # u1
    movq    %r9, -16(%rbp)    # v1
    movq    16(%rbp), %rax
    movq    %rax, -24(%rbp)   # u2
    movq    24(%rbp), %rax
    movq    %rax, -32(%rbp)   # v2
    movq    32(%rbp), %rax
    movq    %rax, -40(%rbp)   # w
    movq    40(%rbp), %rax
    movq    %rax, -48(%rbp)   # x
    movq    48(%rbp), %rax
    movq    %rax, -56(%rbp)   # y
    movq    56(%rbp), %rax
    movq    %rax, -64(%rbp)   # z

    # ---- Step 1: A = A + u1*v1^T + u2*v2^T ----
    xorq    %rax, %rax        # i = 0
.L1_outer:
    movq    -8(%rbp), %r8     # u1
    movq    -16(%rbp), %r9    # v1
    movq    -24(%rbp), %r10   # u2
    movq    -32(%rbp), %r11   # v2
    movsd   (%r8,%rax,8), %xmm0   # u1[i]
    movsd   (%r10,%rax,8), %xmm2  # u2[i]
    xorq    %rdx, %rdx        # j = 0
.L1_inner:
    movsd   (%r9,%rdx,8), %xmm1   # v1[j]
    mulsd   %xmm1, %xmm0          # u1[i]*v1[j]
    movsd   (%r11,%rdx,8), %xmm3  # v2[j]
    mulsd   %xmm3, %xmm2          # u2[i]*v2[j]
    addsd   %xmm2, %xmm0          # sum
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (,%rcx,8), %rcx
    addq    %r12, %rcx
    movsd   (%rcx), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rcx)
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L1_inner
    incq    %rax
    cmpq    %r15, %rax
    jne     .L1_outer

    # ---- Step 2: x = x + beta * (A^T y) + z ----
    xorq    %rax, %rax        # i = 0
.L2_outer:
    xorpd   %xmm0, %xmm0      # sum = 0
    xorq    %rdx, %rdx        # j = 0
.L2_inner:
    movq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %rax, %rcx
    leaq    (,%rcx,8), %rcx
    addq    %r12, %rcx       # &A[j*n+i]
    movsd   (%rcx), %xmm1
    movq    -56(%rbp), %r14  # y
    movsd   (%r14,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L2_inner
    mulsd   %xmm7, %xmm0      # beta * sum
    movq    -64(%rbp), %rbx  # z
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movq    -48(%rbp), %rcx  # x
    movsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jne     .L2_outer

    # ---- Step 3: w = w + alpha * A x ----
    xorq    %rax, %rax        # i = 0
.L3_outer:
    xorpd   %xmm0, %xmm0      # sum = 0
    xorq    %rdx, %rdx        # j = 0
.L3_inner:
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (,%rcx,8), %rcx
    addq    %r12, %rcx       # &A[i*n+j]
    movsd   (%rcx), %xmm1
    movq    -48(%rbp), %r13  # x
    movsd   (%r13,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L3_inner
    mulsd   %xmm6, %xmm0      # alpha * sum
    movq    -40(%rbp), %r13  # w
    movsd   (%r13,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jne     .L3_outer

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
