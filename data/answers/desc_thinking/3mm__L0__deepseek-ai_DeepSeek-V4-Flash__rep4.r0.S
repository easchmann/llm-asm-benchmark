    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9  = E, 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F
    # 32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G

    # Save some registers for readability
    movq    %rdi, %r10          # ni
    movq    %rsi, %r11          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r13          # nl
    movq    %r8,  %r14          # nm

    # Pointer setup
    movq    8(%rbp), %r15       # A
    movq    16(%rbp), %rbx      # B
    movq    24(%rbp), %rcx      # F (scratch)
    movq    32(%rbp), %rdx      # C
    movq    40(%rbp), %rsi      # D
    movq    48(%rbp), %rdi      # G

    # --------------------------
    # Step 1: Compute E = A*B
    # E is r9, dimensions: ni x nj
    # A is r15 (ni x nk), B is rbx (nk x nj)
    # --------------------------
    xorq    %rax, %rax
.L1i:
    xorq    %rbp, %rbp          # j = 0
.L1j:
    # Compute E[i*nj + j]
    movq    %rax, %r8           # i
    imulq   %r11, %r8           # i*nj
    addq    %rbp, %r8           # + j
    leaq    (%r9,%r8,8), %r8    # &E[i*nj+j]

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %r10          # k = 0
    xorq    %r10, %r10

.L1k:
    # Load A[i*nk+k]
    movq    %rax, %r8
    imulq   %r12, %r8           # i*nk
    addq    %r10, %r8           # + k
    vbroadcastsd (%r15,%r8,8), %ymm1

    # Load B[k*nj + (j..j+3)] if possible, else scalar
    movq    %r10, %r8
    imulq   %r11, %r8           # k*nj
    addq    %rbp, %r8
    # Check if j+4 <= nj
    leaq    4(%rbp), %r9_tmp
    movq    %r11, %r9_tmp2
    cmpq    %rbp, %r11
    jl      .L1scalar
    cmpq    %r11, %r9_tmp
    jg      .L1scalar

    vmovupd (%rbx,%r8,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    jmp     .L1cont

.L1scalar:
    vmovsd  (%rbx,%r8,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .L1k
    vmovsd  %xmm0, (%r8)
    jmp     .L1jcont

.L1cont:
    addq    $4, %r10
    cmpq    %r12, %r10
    jl      .L1k

    vmovupd %ymm0, (%r8)

.L1jcont:
    incq    %rbp
    cmpq    %r11, %rbp
    jl      .L1j

    incq    %rax
    cmpq    %r10, %rax
    jl      .L1i

    # --------------------------
    # Step 2: Compute F = C*D
    # F is rcx (nj x nl), C is rdx (nj x nm), D is rsi (nm x nl)
    # --------------------------
    xorq    %rax, %rax
.L2i:
    xorq    %rbp, %rbp          # j = 0
.L2j:
    movq    %rax, %r8
    imulq   %r13, %r8           # i*nl
    addq    %rbp, %r8
    leaq    (%rcx,%r8,8), %r8   # &F[i*nl+j]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10

.L2k:
    # C[i*nm+k]
    movq    %rax, %r9
    imulq   %r14, %r9
    addq    %r10, %r9
    vbroadcastsd (%rdx,%r9,8), %ymm1

    movq    %r10, %r9
    imulq   %r13, %r9
    addq    %rbp, %r9
    # Check vectorization
    leaq    4(%rbp), %r9_tmp
    cmpq    %r11, %rbp
    jge     .L2scalar
    cmpq    %r13, %r9_tmp
    jg      .L2scalar

    vmovupd (%rsi,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r10
    jmp     .L2check

.L2scalar:
    vmovsd  (%rsi,%r9,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %r10

.L2check:
    cmpq    %r14, %r10
    jl      .L2k

    # Store (could be scalar or vector)
    vmovupd %ymm0, (%r8)

.L2jcont:
    incq    %rbp
    cmpq    %r13, %rbp
    jl      .L2j

    incq    %rax
    cmpq    %r11, %rax
    jl      .L2i

    # --------------------------
    # Step 3: Compute G = E*F
    # G is rdi (ni x nl), E is r9 (ni x nj), F is rcx (nj x nl)
    # --------------------------
    xorq    %rax, %rax
.L3i:
    xorq    %rbp, %rbp          # j = 0
.L3j:
    movq    %rax, %r8
    imulq   %r13, %r8
    addq    %rbp, %r8
    leaq    (%rdi,%r8,8), %r8   # &G[i*nl+j]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10

.L3k:
    # E[i*nj+k]
    movq    %rax, %r9
    imulq   %r11, %r9
    addq    %r10, %r9
    vbroadcastsd (%r9,%r9,8), %ymm1   # note: need compute address correctly

    # instead we compute address:
    movq    %rax, %r9
    imulq   %r11, %r9
    addq    %r10, %r9
    vbroadcastsd (%r9,%r9,8), %ymm1

    # F[k*nl+j]
    movq    %r10, %r9
    imulq   %r13, %r9
    addq    %rbp, %r9
    # check vectorization
    leaq    4(%rbp), %r9_tmp
    cmpq    %r13, %r9_tmp
    jg      .L3scalar

    vmovupd (%rcx,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r10
    jmp     .L3check

.L3scalar:
    vmovsd  (%rcx,%r9,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %r10

.L3check:
    cmpq    %r11, %r10
    jl      .L3k

    vmovupd %ymm0, (%r8)

.L3jcont:
    incq    %rbp
    cmpq    %r13, %rbp
    jl      .L3j

    incq    %rax
    cmpq    %r10, %rax
    jl      .L3i

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
