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
    subq    $40, %rsp

    # Register assignments:
    # rbx=ni, r12=nj, r13=nk, r14=nl, r15=tmp
    # xmm12=alpha, xmm13=beta

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15

    # scratch: -8=A, -16=B, -24=C, -32=D
    movq    %r9, -8(%rbp)
    movq    16(%rbp), %rax
    movq    %rax, -16(%rbp)
    movq    24(%rbp), %rax
    movq    %rax, -24(%rbp)
    movq    32(%rbp), %rax
    movq    %rax, -32(%rbp)

    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13

    # ---- PART 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----

    xorq    %r8, %r8
.L_i1:
    cmpq    %rbx, %r8
    jge     .L_i1_end

    # Arow = A + i*nk*8
    movq    %r8, %rax
    imulq   %r13, %rax
    movq    -8(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx    # rdx = &A[i][0]

    xorq    %r10, %r10
.L_j1:
    cmpq    %r12, %r10
    jge     .L_j1_end

    # Bcol = B + j*8
    movq    -16(%rbp), %r11
    leaq    (%r11,%r10,8), %r11    # r11 = &B[0][j]

    # dot product over k
    xorps   %xmm0, %xmm0
    movq    %rdx, %rcx             # rcx = A walker
    movq    %r11, %r9              # r9 = B walker
    movq    %r13, %rax             # k counter = nk
    testq   %rax, %rax
    jz      .L_store1

.L_k1:
    movsd   (%rcx), %xmm1
    mulsd   (%r9), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rcx               # advance A by 1 double
    leaq    (%r9,%r12,8), %r9      # advance B by nj doubles = 8*nj bytes
    decq    %rax
    jnz     .L_k1

.L_store1:
    mulsd   %xmm12, %xmm0           # * alpha
    # tmp[i][j] = tmp + (i*nj + j)*8
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    movsd   %xmm0, (%r15,%rax,8)

    incq    %r10
    jmp     .L_j1
.L_j1_end:
    incq    %r8
    jmp     .L_i1
.L_i1_end:

    # ---- PART 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----

    xorq    %r8, %r8
.L_i2:
    cmpq    %rbx, %r8
    jge     .L_i2_end

    # tmprow = tmp + i*nj*8
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r15,%rax,8), %rdx    # rdx = &tmp[i][0]

    # Drow = D + i*nl*8
    movq    %r8, %rax
    imulq   %r14, %rax
    movq    -32(%rbp), %r11
    leaq    (%r11,%rax,8), %r11    # r11 = &D[i][0]

    xorq    %r10, %r10
.L_j2:
    cmpq    %r14, %r10
    jge     .L_j2_end

    # Ccol = C + j*8
    movq    -24(%rbp), %rcx
    leaq    (%rcx,%r10,8), %rcx    # rcx = &C[0][j]

    # dot product over k = 0..nj-1: tmp[i][k]*C[k][j]
    xorps   %xmm0, %xmm0
    movq    %rdx, %r9              # r9 = tmp walker
    # rcx = C walker (already)
    movq    %r12, %rax             # k counter = nj
    testq   %rax, %rax
    jz      .L_store2

.L_k2:
    movsd   (%r9), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r9                # advance tmp by 1 double
    leaq    (%rcx,%r14,8), %rcx    # advance C by nl doubles = 8*nl bytes
    decq    %rax
    jnz     .L_k2

.L_store2:
    movsd   (%r11,%r10,8), %xmm1   # D[i][j]
    mulsd   %xmm13, %xmm1           # * beta
    addsd   %xmm0, %xmm1            # + sum
    movsd   %xmm1, (%r11,%r10,8)

    incq    %r10
    jmp     .L_j2
.L_j2_end:
    incq    %r8
    jmp     .L_i2
.L_i2_end:

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
