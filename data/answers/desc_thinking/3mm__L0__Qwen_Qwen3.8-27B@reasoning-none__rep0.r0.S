.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r12
    movq    %r8,  %r11
    movq    %r9,  %r10
    movq    16(%rbp), %r9
    movq    24(%rbp), %r8
    movq    32(%rbp), %rcx
    movq    40(%rbp), %rdx
    movq    48(%rbp), %rsi
    movq    56(%rbp), %rdi

    # Save all pointers/sizes to stack (rbp-relative, negative offsets)
    # rbp-8=ni, rbp-16=nj, rbp-24=nk, rbp-32=nl, rbp-40=nm
    # rbp-48=E, rbp-56=A, rbp-64=B, rbp-72=F, rbp-80=C, rbp-88=D, rbp-96=G
    movq    %r15, -8(%rbp)
    movq    %r14, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r12, -32(%rbp)
    movq    %r11, -40(%rbp)
    movq    %r10, -48(%rbp)
    movq    %r9,  -56(%rbp)
    movq    %r8,  -64(%rbp)
    movq    %rcx, -72(%rbp)
    movq    %rdx, -80(%rbp)
    movq    %rsi, -88(%rbp)
    movq    %rdi, -96(%rbp)

    # ===== Step 1: E = A*B =====
    xorq    %rax, %rax
    .L1i:
    cmpq    -8(%rbp), %rax
    jge     .L1end
    xorq    %rbx, %rbx
    .L1j:
    cmpq    -16(%rbp), %rbx
    jge     .L1iend
    # &E[i*nj+j]
    movq    %rax, %r12
    movq    -16(%rbp), %r13
    imulq   %r13, %r12
    addq    %rbx, %r12
    salq    $3, %r12
    movq    -48(%rbp), %r13
    addq    %r13, %r12
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12)
    xorq    %rcx, %rcx
    .L1k:
    movq    -24(%rbp), %r13
    cmpq    %r13, %rcx
    jge     .L1jend
    # &A[i*nk+k]
    movq    %rax, %rdx
    movq    -24(%rbp), %r13
    imulq   %r13, %rdx
    addq    %rcx, %rdx
    salq    $3, %rdx
    movq    -56(%rbp), %r13
    addq    %r13, %rdx
    movsd   (%rdx), %xmm0
    # &B[k*nj+j]
    movq    %rcx, %r13
    movq    -16(%rbp), %r14
    imulq   %r14, %r13
    addq    %rbx, %r13
    salq    $3, %r13
    movq    -64(%rbp), %r14
    addq    %r14, %r13
    movsd   (%r13), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r12), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12)
    incq    %rcx
    jmp     .L1k
    .L1jend:
    incq    %rbx
    jmp     .L1j
    .L1iend:
    incq    %rax
    jmp     .L1i
    .L1end:

    # ===== Step 2: F = C*D =====
    xorq    %rax, %rax
    .L2i:
    movq    -16(%rbp), %r14
    cmpq    %r14, %rax
    jge     .L2end
    xorq    %rbx, %rbx
    .L2j:
    movq    -32(%rbp), %r12
    cmpq    %r12, %rbx
    jge     .L2iend
    # &F[i*nl+j]
    movq    %rax, %r13
    movq    -32(%rbp), %r14
    imulq   %r14, %r13
    addq    %rbx, %r13
    salq    $3, %r13
    movq    -72(%rbp), %r14
    addq    %r14, %r13
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r13)
    xorq    %rsi, %rsi
    .L2k:
    movq    -40(%rbp), %r14
    cmpq    %r14, %rsi
    jge     .L2jend
    # &C[i*nm+k]
    movq    %rax, %rdx
    movq    -40(%rbp), %r14
    imulq   %r14, %rdx
    addq    %rsi, %rdx
    salq    $3, %rdx
    movq    -80(%rbp), %r14
    addq    %r14, %rdx
    movsd   (%rdx), %xmm0
    # &D[k*nl+j]
    movq    %rsi, %r14
    movq    -32(%rbp), %r15
    imulq   %r15, %r14
    addq    %rbx, %r14
    salq    $3, %r14
    movq    -88(%rbp), %r15
    addq    %r15, %r14
    movsd   (%r14), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r13), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13)
    incq    %rsi
    jmp     .L2k
    .L2jend:
    incq    %rbx
    jmp     .L2j
    .L2iend:
    incq    %rax
    jmp     .L2i
    .L2end:

    # ===== Step 3: G = E*F =====
    xorq    %rax, %rax
    .L3i:
    movq    -8(%rbp), %r15
    cmpq    %r15, %rax
    jge     .L3end
    xorq    %rbx, %rbx
    .L3j:
    movq    -32(%rbp), %r12
    cmpq    %r12, %rbx
    jge     .L3iend
    # &G[i*nl+j]
    movq    %rax, %r13
    movq    -32(%rbp), %r14
    imulq   %r14, %r13
    addq    %rbx, %r13
    salq    $3, %r13
    movq    -96(%rbp), %r14
    addq    %r14, %r13
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r13)
    xorq    %rcx, %rcx
    .L3k:
    movq    -16(%rbp), %r14
    cmpq    %r14, %rcx
    jge     .L3jend
    # &E[i*nj+k]
    movq    %rax, %rdx
    movq    -16(%rbp), %r14
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    salq    $3, %rdx
    movq    -48(%rbp), %r14
    addq    %r14, %rdx
    movsd   (%rdx), %xmm0
    # &F[k*nl+j]
    movq    %rcx, %r14
    movq    -32(%rbp), %r15
    imulq   %r15, %r14
    addq    %rbx, %r14
    salq    $3, %r14
    movq    -72(%rbp), %r15
    addq    %r15, %r14
    movsd   (%r14), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r13), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13)
    incq    %rcx
    jmp     .L3k
    .L3jend:
    incq    %rbx
    jmp     .L3j
    .L3iend:
    incq    %rax
    jmp     .L3i
    .L3end:

    addq    $48, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size mm3, .-mm3
