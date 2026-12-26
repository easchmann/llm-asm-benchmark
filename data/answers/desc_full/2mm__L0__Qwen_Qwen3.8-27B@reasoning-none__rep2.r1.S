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
    subq    $32, %rsp

    # Sizes
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl

    # alpha, beta
    movq    %r8, -8(%rbp)
    movq    %r9, -16(%rbp)

    # Pointers (loaded once, kept in registers)
    movq    8(%rbp), %rax      # tmp
    movq    16(%rbp), %rbx     # A
    movq    24(%rbp), %r10     # B
    movq    32(%rbp), %r11     # C
    movq    40(%rbp), %r14     # D (overwriting nk, so save nk first)

    # Save nk to stack since r14 will be D
    movq    %r14, -24(%rbp)

    # ============ Part 1: tmp = alpha * A * B ============
    testq   %r12, %r12
    je      .Lpart2

    movq    $0, %r8            # i

.Lloop_i1:
    testq   %r13, %r13
    je      .Lnext_i1

    movq    $0, %r9            # j

.Lloop_j1:
    # tmp[i*nj + j] = 0
    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rdx,8)

    testq   %r14, %r14
    je      .Lnext_j1

    movq    $0, %r10           # k -- but r10 is B! Use rdx for k.
    # Let me use rdx for k, but rdx is used for index calc. 
    # I'll use a different register. Let me use r11 for k... but r11 is C.
    # Let me just reload B from memory when needed.
    # Actually, let me use rsi for k.
    movq    $0, %rsi           # k

.Lloop_k1:
    # A[i*nk + k]
    movq    %r8, %rdx
    imulq   %r14, %rdx
    addq    %rsi, %rdx
    movsd   (%rbx,%rdx,8), %xmm2

    # B[k*nj + j]
    movq    %rsi, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx
    movq    24(%rbp), %rcx     # reload B
    movsd   (%rcx,%rdx,8), %xmm3

    # tmp += alpha * A * B
    mulsd   %xmm3, %xmm2
    mulsd   -8(%rbp), %xmm2

    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx
    addsd   %xmm2, (%rax,%rdx,8)

    incq    %rsi
    cmpq    %r14, %rsi
    jne     .Lloop_k1

.Lnext_j1:
    incq    %r9
    cmpq    %r13, %r9
    jne     .Lloop_j1

.Lnext_i1:
    incq    %r8
    cmpq    %r12, %r8
    jne     .Lloop_i1

.Lpart2:
    testq   %r12, %r12
    je      .Ldone

    movq    $0, %r8            # i

.Lloop_i2:
    testq   %r15, %r15
    je      .Lnext_i2

    movq    $0, %r9            # j

.Lloop_j2:
    # D[i*nl + j] *= beta
    movq    %r8, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    mulsd   -16(%rbp), (%r14,%rdx,8)

    testq   %r13, %r13
    je      .Lnext_j2

    movq    $0, %rsi           # k

.Lloop_k2:
    # tmp[i*nj + k]
    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %rsi, %rdx
    movsd   (%rax,%rdx,8), %xmm2

    # C[k*nl + j]
    movq    %rsi, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    movsd   (%r11,%rdx,8), %xmm3

    # D += tmp * C
    mulsd   %xmm3, %xmm2

    movq    %r8, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    addsd   %xmm2, (%r14,%rdx,8)

    incq    %rsi
    cmpq    %r13, %rsi
    jne     .Lloop_k2

.Lnext_j2:
    incq    %r9
    cmpq    %r15, %r9
    jne     .Lloop_j2

.Lnext_i2:
    incq    %r8
    cmpq    %r12, %r8
    jne     .Lloop_i2

.Ldone:
    addq    $32, %rsp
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
