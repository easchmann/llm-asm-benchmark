.file "mm2.s"
.globl mm2
.text
.p2align 4

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # Save alpha and beta
    movsd   %xmm0, -8(%rbp)     # alpha
    movsd   %xmm1, -16(%rbp)    # beta

    # Pointers
    movq    %r8, %r10           # r10 = tmp
    movq    %r9, %r11           # r11 = A
    movq    8(%rbp), %rbx       # rbx = B
    movq    16(%rbp), %rax      # rax = C
    movq    24(%rbp), %rcx      # rcx = D

    # Part 1: tmp = alpha * A * B
    testq   %r12, %r12
    je      .Lpart2

    movq    $0, %rdi            # i

.Lloop_i1:
    movq    $0, %rsi            # j
.Lloop_j1:
    # tmp_idx = i*nj + j (in %rdx)
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    addq    %rsi, %rdx

    # Zero tmp element
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%rdx,8)

    testq   %r14, %r14
    je      .Lnext_j1

    movq    $0, %r9             # k

.Lloop_k1:
    # A[i*nk + k]
    movq    %rdi, %r8
    imulq   %r14, %r8
    addq    %r9, %r8
    movsd   (%r11,%r8,8), %xmm2

    # B[k*nj + j]
    movq    %r9, %r8
    imulq   %r13, %r8
    addq    %rsi, %r8
    movsd   (%rbx,%r8,8), %xmm3

    # tmp += alpha * A * B
    mulsd   %xmm3, %xmm2
    mulsd   -8(%rbp), %xmm2
    # xmm2 = alpha * A * B
    # Add to tmp[idx]
    movsd   (%r10,%rdx,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r10,%rdx,8)

    incq    %r9
    cmpq    %r14, %r9
    jne     .Lloop_k1

.Lnext_j1:
    incq    %rsi
    cmpq    %r13, %rsi
    jne     .Lloop_j1

    incq    %rdi
    cmpq    %r12, %rdi
    jne     .Lloop_i1

.Lpart2:
    testq   %r12, %r12
    je      .Ldone

    movq    $0, %rdi            # i

.Lloop_i2:
    movq    $0, %rsi            # j
.Lloop_j2:
    # D_idx = i*nl + j (in %rdx)
    movq    %rdi, %rdx
    imulq   %r15, %rdx
    addq    %rsi, %rdx

    # D[idx] *= beta
    movsd   (%rcx,%rdx,8), %xmm2
    mulsd   -16(%rbp), %xmm2
    movsd   %xmm2, (%rcx,%rdx,8)

    testq   %r13, %r13
    je      .Lnext_j2

    movq    $0, %r9             # k

.Lloop_k2:
    # tmp[i*nj + k]
    movq    %rdi, %r8
    imulq   %r13, %r8
    addq    %r9, %r8
    movsd   (%r10,%r8,8), %xmm2

    # C[k*nl + j]
    movq    %r9, %r8
    imulq   %r15, %r8
    addq    %rsi, %r8
    movsd   (%rax,%r8,8), %xmm3

    # D[idx] += tmp * C
    mulsd   %xmm3, %xmm2
    # xmm2 = tmp * C
    # Add to D[idx]
    movsd   (%rcx,%rdx,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rcx,%rdx,8)

    incq    %r9
    cmpq    %r13, %r9
    jne     .Lloop_k2

.Lnext_j2:
    incq    %rsi
    cmpq    %r15, %rsi
    jne     .Lloop_j2

    incq    %rdi
    cmpq    %r12, %rdi
    jne     .Lloop_i2

.Ldone:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
