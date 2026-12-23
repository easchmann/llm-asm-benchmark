    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $224, %rsp

    # ---- Save parameters ----
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    movq    %rdi, -8(%rbp)          # ni
    movq    %rsi, -16(%rbp)         # nj
    movq    %rdx, -24(%rbp)         # nk
    movq    %rcx, -32(%rbp)         # nl
    vmovapd %xmm0, %xmm15           # alpha
    vmovapd %xmm1, %xmm14           # beta

    # Stack args (after ret addr and saved rbp):
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    movq    %r8,  -40(%rbp)         # tmp
    movq    %r9,  -48(%rbp)         # A
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)         # B
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)         # C
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)         # D

    # Bounds
    movq    -8(%rbp), %r8           # ni
    movq    -16(%rbp), %r9          # nj
    movq    -24(%rbp), %r10         # nk
    movq    -32(%rbp), %r11         # nl

    # =========== PART 1 ===========
    # tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)
    xorq    %r12, %r12              # i = 0
.L_i1:
    cmpq    %r8, %r12
    jge     .L_end1

    # A row = A + i*nk
    movq    %r12, %rax
    imulq   %r10, %rax
    movq    -48(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx     # rdx = &A[i][0]

    xorq    %r13, %r13              # j = 0
.L_j1:
    cmpq    %r9, %r13
    jge     .L_j1_end

    # tmp offset = i*nj + j
    movq    %r12, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    movq    -40(%rbp), %r14
    leaq    (%r14,%rax,8), %r14     # r14 = &tmp[i][j]

    # B col ptr = B + j
    movq    -56(%rbp), %r15
    leaq    (%r15,%r13,8), %r15     # r15 = &B[0][j]

    # row pointer for A (fresh)
    movq    %r12, %rax
    imulq   %r10, %rax
    movq    -48(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx

    # stride for B = nk*8
    movq    %r10, %rax
    shlq    $3, %rax

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %rcx
    testq   %rcx, %rcx
    je      .L_store1
.L_k1:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%r15), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    addq    %rax, %r15
    decq    %rcx
    jnz     .L_k1
.L_store1:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14)

    incq    %r13
    jmp     .L_j1
.L_j1_end:
    incq    %r12
    jmp     .L_i1

.L_end1:

    # =========== PART 2 ===========
    # D(i,j) = beta*D(i,j) + sum_k tmp(i,k)*C(k,j)
    movq    -8(%rbp), %r8           # ni
    movq    -16(%rbp), %r9          # nj
    movq    -24(%rbp), %r10         # nk (unused)
    movq    -32(%rbp), %r11         # nl

    xorq    %r12, %r12              # i
.L_i2:
    cmpq    %r8, %r12
    jge     .L_end2

    # tmp row = tmp + i*nj
    movq    %r12, %rax
    imulq   %r9, %rax
    movq    -40(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx     # rdx = &tmp[i][0]

    # D row = D + i*nl
    movq    %r12, %rax
    imulq   %r11, %rax
    movq    -72(%rbp), %r14
    leaq    (%r14,%rax,8), %r14     # r14 = &D[i][0]

    xorq    %r13, %r13              # j
.L_j2:
    cmpq    %r11, %r13
    jge     .L_j2_end

    # C col ptr = C + j
    movq    -64(%rbp), %r15
    leaq    (%r15,%r13,8), %r15     # r15 = &C[0][j]

    # stride for C = nl*8
    movq    %r11, %rax
    shlq    $3, %rax

    # tmp run ptr (fresh)
    movq    %r12, %rcx
    imulq   %r9, %rcx
    movq    -40(%rbp), %rdx
    leaq    (%rdx,%rcx,8), %rdx

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r9, %rcx               # k over nj
    testq   %rcx, %rcx
    je      .L_store2
.L_k2:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%r15), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    addq    %rax, %r15
    decq    %rcx
    jnz     .L_k2
.L_store2:
    vmovsd  (%r14,%r13,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%r13,8)

    incq    %r13
    jmp     .L_j2
.L_j2_end:
    incq    %r12
    jmp     .L_i2

.L_end2:

    addq    $224, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
