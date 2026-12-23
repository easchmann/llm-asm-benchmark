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
    subq    $16, %rsp

    # Preserve the scalar arguments and broadcast them for vector use.
    movsd   %xmm0, -48(%rbp)          # alpha
    movsd   %xmm1, -56(%rbp)          # beta
    vbroadcastsd -48(%rbp), %ymm14
    vbroadcastsd -56(%rbp), %ymm15

    # Establish the working register assignments.
    movq    %rdi, %r12                # r12 = ni
    movq    %rsi, %r13                # r13 = nj
    movq    %rdx, %r14                # r14 = nk (first pass)
    movq    %rcx, %r15                # r15 = nl
    movq    %r8,  %rbx                # rbx = tmp
    movq    %r9,  %rdi                # rdi = current A row
    movq    16(%rbp), %rsi            # rsi = B

    # First pass: tmp = alpha * A * B.
    movq    %r13, %rax
    shlq    $3, %rax                  # rax = B row stride in bytes
    movq    %r13, %r11
    andq    $-4, %r11                 # vector-column limit for nj
    xorl    %r8d, %r8d                # i = 0

.Lp1_outer:
    xorl    %r9d, %r9d                # j = 0
    cmpq    %r11, %r9
    jae     .Lp1_tail_check

.Lp1_vector:
    vxorpd  %ymm2, %ymm2, %ymm2       # four zero accumulators
    movq    %rdi, %rdx                # A(i,0)
    leaq    (%rsi,%r9,8), %rcx        # B(0,j)
    xorl    %r10d, %r10d              # k = 0

.Lp1_vector_k:
    vbroadcastsd (%rdx), %ymm0        # A(i,k)
    vmulpd  %ymm0, %ymm14, %ymm0      # alpha * A(i,k)
    vmovupd (%rcx), %ymm1             # B(k,j..j+3)
    vmulpd  %ymm1, %ymm0, %ymm1       # (alpha * A) * B
    vaddpd  %ymm1, %ymm2, %ymm2

    addq    $8, %rdx
    addq    %rax, %rcx
    incq    %r10
    cmpq    %r14, %r10
    jb      .Lp1_vector_k

    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx                 # i*nj + j
    vmovupd %ymm2, (%rbx,%rdx,8)

    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lp1_vector

.Lp1_tail_check:
    cmpq    %r13, %r9
    jae     .Lp1_next_i

.Lp1_scalar:
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    %rdi, %rdx                # A(i,0)
    leaq    (%rsi,%r9,8), %rcx        # B(0,j)
    xorl    %r10d, %r10d              # k = 0

.Lp1_scalar_k:
    vmovq   (%rdx), %xmm0             # A(i,k)
    vmulsd  %xmm0, %xmm14, %xmm0      # alpha * A(i,k)
    vmulsd  (%rcx), %xmm0, %xmm0      # (alpha * A) * B(k,j)
    vaddsd  %xmm0, %xmm2, %xmm2

    addq    $8, %rdx
    addq    %rax, %rcx
    incq    %r10
    cmpq    %r14, %r10
    jb      .Lp1_scalar_k

    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx
    vmovsd  %xmm2, (%rbx,%rdx,8)

    incq    %r9
    cmpq    %r13, %r9
    jb      .Lp1_scalar

.Lp1_next_i:
    incq    %r8
    leaq    (%rdi,%r14,8), %rdi       # advance A by nk doubles
    cmpq    %r12, %r8
    jb      .Lp1_outer

    # Second pass: D = beta * D + tmp * C.
    movq    24(%rbp), %rdi            # rdi = C
    movq    32(%rbp), %rsi            # rsi = D
    movq    %r15, %r14
    shlq    $3, %r14                  # r14 = C/D row stride in bytes
    movq    %r15, %r11
    andq    $-4, %r11                 # vector-column limit for nl
    xorl    %r8d, %r8d                # i = 0

.Lp2_outer:
    xorl    %r9d, %r9d                # j = 0
    cmpq    %r11, %r9
    jae     .Lp2_tail_check

.Lp2_vector:
    # rax = &D(i,j), then accumulator = D(i,j..j+3) * beta.
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    leaq    (%rsi,%rax,8), %rax
    vmovupd (%rax), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm2

    movq    %r8, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdx       # tmp(i,0)
    leaq    (%rdi,%r9,8), %rcx        # C(0,j)
    xorl    %r10d, %r10d              # k = 0

.Lp2_vector_k:
    vbroadcastsd (%rdx), %ymm0        # tmp(i,k)
    vmovupd (%rcx), %ymm1             # C(k,j..j+3)
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    addq    $8, %rdx
    addq    %r14, %rcx
    incq    %r10
    cmpq    %r13, %r10
    jb      .Lp2_vector_k

    vmovupd %ymm2, (%rax)
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lp2_vector

.Lp2_tail_check:
    cmpq    %r15, %r9
    jae     .Lp2_next_i

.Lp2_scalar:
    # rax = &D(i,j), then accumulator = D(i,j) * beta.
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    leaq    (%rsi,%rax,8), %rax
    vmovq   (%rax), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    movq    %r8, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdx       # tmp(i,0)
    leaq    (%rdi,%r9,8), %rcx        # C(0,j)
    xorl    %r10d, %r10d              # k = 0

.Lp2_scalar_k:
    vmovq   (%rdx), %xmm0             # tmp(i,k)
    vmulsd  (%rcx), %xmm0, %xmm0      # tmp(i,k) * C(k,j)
    vaddsd  %xmm0, %xmm2, %xmm2

    addq    $8, %rdx
    addq    %r14, %rcx
    incq    %r10
    cmpq    %r13, %r10
    jb      .Lp2_scalar_k

    vmovsd  %xmm2, (%rax)
    incq    %r9
    cmpq    %r15, %r9
    jb      .Lp2_scalar

.Lp2_next_i:
    incq    %r8
    cmpq    %r12, %r8
    jb      .Lp2_outer

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
