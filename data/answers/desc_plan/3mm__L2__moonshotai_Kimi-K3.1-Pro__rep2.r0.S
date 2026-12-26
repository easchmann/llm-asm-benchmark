    .text
    .globl  mm3
    .type   mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Preserve the dimensions in callee-saved registers.
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r8,  %rbx              # nm

    # Local pointer slots, all addressed relative to RBP:
    #   -48: E    -56: A    -64: B    -72: F
    #   -80: C    -88: D    -96: G   -104: vector column limit
    movq    %r9, -48(%rbp)

    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)         # A
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)         # B
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)         # F
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)         # C
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)         # D
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)         # G

    # ------------------------------------------------------------------
    # Stage 1: E = A * B
    # R = ni (R12), K = nk (R14), N = nj (R13)
    # ------------------------------------------------------------------
    movq    -56(%rbp), %r9          # current A row
    movq    -48(%rbp), %r8          # current E row

    movq    %r13, %r10
    shlq    $3, %r10                # B/E row stride: 8*nj
    movq    %r14, %r11
    shlq    $3, %r11                # A row stride: 8*nk

    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, -104(%rbp)        # 4*floor(nj/4)

    xorl    %eax, %eax              # i = 0

.Ls1_row:
    xorl    %ecx, %ecx              # j = 0

.Ls1_vector_test:
    cmpq    -104(%rbp), %rcx
    jge     .Ls1_scalar_test

    movq    -64(%rbp), %rdi
    leaq    (%rdi,%rcx,8), %rdi     # &B[0][j]
    movq    %r9, %rsi               # &A[i][0]
    xorl    %edx, %edx              # k = 0
    vxorpd  %ymm0, %ymm0, %ymm0

.Ls1_vector_k:
    vbroadcastsd (%rsi), %ymm2
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $8, %rsi
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Ls1_vector_k

    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .Ls1_vector_test

.Ls1_scalar_test:
    cmpq    %r13, %rcx
    jge     .Ls1_next_row

    movq    -64(%rbp), %rdi
    leaq    (%rdi,%rcx,8), %rdi     # &B[0][j]
    movq    %r9, %rsi               # &A[i][0]
    xorl    %edx, %edx              # k = 0
    vxorpd  %xmm0, %xmm0, %xmm0

.Ls1_scalar_k:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Ls1_scalar_k

    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Ls1_scalar_test

.Ls1_next_row:
    addq    %r10, %r8
    addq    %r11, %r9
    incq    %rax
    cmpq    %r12, %rax
    jb      .Ls1_row

    # ------------------------------------------------------------------
    # Stage 2: F = C * D
    # R = nj (R13), K = nm (RBX), N = nl (R15)
    # ------------------------------------------------------------------
    movq    -80(%rbp), %r9          # current C row
    movq    -72(%rbp), %r8          # current F row

    movq    %r15, %r10
    shlq    $3, %r10                # D/F row stride: 8*nl
    movq    %rbx, %r11
    shlq    $3, %r11                # C row stride: 8*nm

    movq    %r15, %rax
    andq    $-4, %rax
    movq    %rax, -104(%rbp)        # 4*floor(nl/4)

    xorl    %eax, %eax              # q = 0

.Ls2_row:
    xorl    %ecx, %ecx              # l = 0

.Ls2_vector_test:
    cmpq    -104(%rbp), %rcx
    jge     .Ls2_scalar_test

    movq    -88(%rbp), %rdi
    leaq    (%rdi,%rcx,8), %rdi     # &D[0][l]
    movq    %r9, %rsi               # &C[q][0]
    xorl    %edx, %edx              # m = 0
    vxorpd  %ymm0, %ymm0, %ymm0

.Ls2_vector_k:
    vbroadcastsd (%rsi), %ymm2
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $8, %rsi
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %rbx, %rdx
    jb      .Ls2_vector_k

    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .Ls2_vector_test

.Ls2_scalar_test:
    cmpq    %r15, %rcx
    jge     .Ls2_next_row

    movq    -88(%rbp), %rdi
    leaq    (%rdi,%rcx,8), %rdi     # &D[0][l]
    movq    %r9, %rsi               # &C[q][0]
    xorl    %edx, %edx              # m = 0
    vxorpd  %xmm0, %xmm0, %xmm0

.Ls2_scalar_k:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %rbx, %rdx
    jb      .Ls2_scalar_k

    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Ls2_scalar_test

.Ls2_next_row:
    addq    %r10, %r8
    addq    %r11, %r9
    incq    %rax
    cmpq    %r13, %rax
    jb      .Ls2_row

    # ------------------------------------------------------------------
    # Stage 3: G = E * F
    # R = ni (R12), K = nj (R13), N = nl (R15)
    # ------------------------------------------------------------------
    movq    -48(%rbp), %r9          # current E row
    movq    -96(%rbp), %r8          # current G row

    movq    %r15, %r10
    shlq    $3, %r10                # F/G row stride: 8*nl
    movq    %r13, %r11
    shlq    $3, %r11                # E row stride: 8*nj

    movq    %r15, %rax
    andq    $-4, %rax
    movq    %rax, -104(%rbp)        # 4*floor(nl/4)

    xorl    %eax, %eax              # i = 0

.Ls3_row:
    xorl    %ecx, %ecx              # l = 0

.Ls3_vector_test:
    cmpq    -104(%rbp), %rcx
    jge     .Ls3_scalar_test

    movq    -72(%rbp), %rdi
    leaq    (%rdi,%rcx,8), %rdi     # &F[0][l]
    movq    %r9, %rsi               # &E[i][0]
    xorl    %edx, %edx              # p = 0
    vxorpd  %ymm0, %ymm0, %ymm0

.Ls3_vector_k:
    vbroadcastsd (%rsi), %ymm2
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $8, %rsi
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %r13, %rdx
    jb      .Ls3_vector_k

    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .Ls3_vector_test

.Ls3_scalar_test:
    cmpq    %r15, %rcx
    jge     .Ls3_next_row

    movq    -72(%rbp), %rdi
    leaq    (%rdi,%rcx,8), %rdi     # &F[0][l]
    movq    %r9, %rsi               # &E[i][0]
    xorl    %edx, %edx              # p = 0
    vxorpd  %xmm0, %xmm0, %xmm0

.Ls3_scalar_k:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    %r10, %rdi
    incq    %rdx
    cmpq    %r13, %rdx
    jb      .Ls3_scalar_k

    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Ls3_scalar_test

.Ls3_next_row:
    addq    %r10, %r8
    addq    %r11, %r9
    incq    %rax
    cmpq    %r12, %rax
    jb      .Ls3_row

    vzeroupper

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
