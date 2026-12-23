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

    # Sizes
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl

    # alpha, beta - save to stack since they're in SSE registers
    # Actually, alpha and beta are passed as doubles in xmm0 and xmm1 per System V
    # Let me re-read: the function signature is void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    # So the first 4 are in rdi, rsi, rdx, rcx
    # alpha (double) -> xmm0
    # beta (double) -> xmm1
    # tmp (pointer) -> r8
    # A (pointer) -> r9
    # B (pointer) -> stack +8 (since 7th arg goes on stack)
    # C (pointer) -> stack +16
    # D (pointer) -> stack +24

    # Save alpha and beta
    movsd   %xmm0, -8(%rbp)    # alpha
    movsd   %xmm1, -16(%rbp)   # beta

    # Pointers
    movq    %r8, %r10          # tmp
    movq    %r9, %r11          # A
    movq    8(%rbp), %rbx      # B
    movq    16(%rbp), %r14     # C - wait, r14 is nk! Let me use a different register
    # Let me redo register allocation:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # r10 = tmp
    # r11 = A
    # rbx = B
    # Need register for C and D

    # Let me use:
    # r10 = tmp
    # r11 = A
    # rbx = B
    # Need 2 more registers for C and D
    # I'll use rax for C and rcx for D

    movq    16(%rbp), %rax     # C
    movq    24(%rbp), %rcx     # D

    # ============ Part 1: tmp = alpha * A * B ============
    testq   %r12, %r12
    je      .Lpart2

    movq    $0, %rdi           # i

.Lloop_i1:
    testq   %r13, %r13
    je      .Lnext_i1

    movq    $0, %rsi           # j

.Lloop_j1:
    # tmp[i*nj + j] = 0
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    addq    %rsi, %rdx
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%rdx,8)

    testq   %r14, %r14
    je      .Lnext_j1

    movq    $0, %rdx           # k

.Lloop_k1:
    # A[i*nk + k]
    movq    %rdi, %r8
    imulq   %r14, %r8
    addq    %rdx, %r8
    movsd   (%r11,%r8,8), %xmm2

    # B[k*nj + j]
    movq    %rdx, %r8
    imulq   %r13, %r8
    addq    %rsi, %r8
    movsd   (%rbx,%r8,8), %xmm3

    # tmp += alpha * A * B
    mulsd   %xmm3, %xmm2
    mulsd   -8(%rbp), %xmm2

    movq    %rdi, %r8
    imulq   %r13, %r8
    addq    %rsi, %r8
    addsd   %xmm2, (%r10,%r8,8)

    incq    %rdx
    cmpq    %r14, %rdx
    jne     .Lloop_k1

.Lnext_j1:
    incq    %rsi
    cmpq    %r13, %rsi
    jne     .Lloop_j1

.Lnext_i1:
    incq    %rdi
    cmpq    %r12, %rdi
    jne     .Lloop_i1

.Lpart2:
    testq   %r12, %r12
    je      .Ldone

    movq    $0, %rdi           # i

.Lloop_i2:
    testq   %r15, %r15
    je      .Lnext_i2

    movq    $0, %rsi           # j

.Lloop_j2:
    # D[i*nl + j] *= beta
    movq    %rdi, %rdx
    imulq   %r15, %rdx
    addq    %rsi, %rdx
    mulsd   -16(%rbp), (%rcx,%rdx,8)

    testq   %r13, %r13
    je      .Lnext_j2

    movq    $0, %rdx           # k

.Lloop_k2:
    # tmp[i*nj + k]
    movq    %rdi, %r8
    imulq   %r13, %r8
    addq    %rdx, %r8
    movsd   (%r10,%r8,8), %xmm2

    # C[k*nl + j]
    movq    %rdx, %r8
    imulq   %r15, %r8
    addq    %rsi, %r8
    movsd   (%rax,%r8,8), %xmm3

    # D += tmp * C
    mulsd   %xmm3, %xmm2

    movq    %rdi, %r8
    imulq   %r15, %r8
    addq    %rsi, %r8
    addsd   %xmm2, (%rcx,%r8,8)

    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Lloop_k2

.Lnext_j2:
    incq    %rsi
    cmpq    %r15, %rsi
    jne     .Lloop_j2

.Lnext_i2:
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
