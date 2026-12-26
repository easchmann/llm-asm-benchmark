.globl mm3
.type mm3, @function

.text
mm3:
    # Save stack args to callee-saved registers BEFORE modifying rsp
    movq    (%rsp),   %r12     # A
    movq    8(%rsp),  %r13     # B
    movq    16(%rsp), %r14     # F
    movq    24(%rsp), %r15     # C
    movq    32(%rsp), %rbx     # D
    movq    40(%rsp), %r10     # G

    # Set up frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp

    # Store register args
    movq    %rdi, -64(%rbp)   # ni
    movq    %rsi, -72(%rbp)   # nj
    movq    %rdx, -80(%rbp)   # nk
    movq    %rcx, -88(%rbp)   # nl
    movq    %r8,  -96(%rbp)   # nm
    movq    %r9,  %r11        # E

    # Precompute strides (in bytes)
    movq    -72(%rbp), %rax   # nj
    shlq    $3, %rax
    movq    %rax, -104(%rbp)  # nj*8

    movq    -80(%rbp), %rax   # nk
    shlq    $3, %rax
    movq    %rax, -112(%rbp)  # nk*8

    movq    -88(%rbp), %rax   # nl
    shlq    $3, %rax
    movq    %rax, -120(%rbp)  # nl*8

    movq    -96(%rbp), %rax   # nm
    shlq    $3, %rax
    movq    %rax, -128(%rbp)  # nm*8

    # ============ Matmul 1: E = A * B ============
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # r12=A, r13=B, r11=E
    # A row stride = nk*8 (-112), B col stride = nj*8 (-104)

    xorq    %rax, %rax           # i = 0
.L1_i:
    # r8 = &A[i][0]
    movq    %r12, %r8
    movq    %rax, %rdx
    movq    -112(%rbp), %rcx     # nk*8
    imulq   %rcx, %rdx
    addq    %rdx, %r8

    xorq    %rcx, %rcx           # j = 0
    movq    -104(%rbp), %r9      # r9 = nj*8
.L1_j:
    # rdx = &B[0][j]
    movq    %r13, %rdx
    movq    %rcx, %rdi
    shlq    $3, %rdi
    addq    %rdi, %rdx

    movq    %r8, %rsi            # rsi = &A[i][0]
    xorpd   %xmm0, %xmm0         # acc = 0

    movq    -80(%rbp), %rdi      # rdi = nk
.L1_k:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r9, %rdx
    decq    %rdi
    jnz     .L1_k

    # Store E[i*nj + j]
    movq    %r11, %rdi
    movq    %rax, %rdx
    imulq   -72(%rbp), %rdx      # i * nj
    addq    %rcx, %rdx           # i*nj + j
    shlq    $3, %rdx
    addq    %rdx, %rdi
    movsd   %xmm0, (%rdi)

    incq    %rcx
    cmpq    -72(%rbp), %rcx
    jl      .L1_j

    incq    %rax
    cmpq    -64(%rbp), %rax
    jl      .L1_i

    # ============ Matmul 2: F = C * D ============
    # F[i][j] = sum_k C[i][k] * D[k][j]
    # r15=C, rbx=D, r14=F
    # C row stride = nm*8 (-128), D col stride = nl*8 (-120)

    xorq    %rax, %rax           # i = 0
.L2_i:
    # r8 = &C[i][0]
    movq    %r15, %r8
    movq    %rax, %rdx
    movq    -128(%rbp), %rcx     # nm*8
    imulq   %rcx, %rdx
    addq    %rdx, %r8

    xorq    %rcx, %rcx           # j = 0
    movq    -120(%rbp), %r9      # r9 = nl*8
.L2_j:
    # rdx = &D[0][j]
    movq    %rbx, %rdx
    movq    %rcx, %rdi
    shlq    $3, %rdi
    addq    %rdi, %rdx

    movq    %r8, %rsi            # rsi = &C[i][0]
    xorpd   %xmm0, %xmm0

    movq    -96(%rbp), %rdi      # rdi = nm
.L2_k:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r9, %rdx
    decq    %rdi
    jnz     .L2_k

    # Store F[i*nl + j]
    movq    %r14, %rdi
    movq    %rax, %rdx
    imulq   -88(%rbp), %rdx      # i * nl
    addq    %rcx, %rdx           # i*nl + j
    shlq    $3, %rdx
    addq    %rdx, %rdi
    movsd   %xmm0, (%rdi)

    incq    %rcx
    cmpq    -88(%rbp), %rcx
    jl      .L2_j

    incq    %rax
    cmpq    -72(%rbp), %rax
    jl      .L2_i

    # ============ Matmul 3: G = E * F ============
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # r11=E, r14=F, r10=G
    # E row stride = nj*8 (-104), F col stride = nl*8 (-120)

    xorq    %rax, %rax           # i = 0
.L3_i:
    # r8 = &E[i][0]
    movq    %r11, %r8
    movq    %rax, %rdx
    movq    -104(%rbp), %rcx     # nj*8
    imulq   %rcx, %rdx
    addq    %rdx, %r8

    xorq    %rcx, %rcx           # j = 0
    movq    -120(%rbp), %r9      # r9 = nl*8
.L3_j:
    # rdx = &F[0][j]
    movq    %r14, %rdx
    movq    %rcx, %rdi
    shlq    $3, %rdi
    addq    %rdi, %rdx

    movq    %r8, %rsi            # rsi = &E[i][0]
    xorpd   %xmm0, %xmm0

    movq    -72(%rbp), %rdi      # rdi = nj
.L3_k:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r9, %rdx
    decq    %rdi
    jnz     .L3_k

    # Store G[i*nl + j]
    movq    %r10, %rdi
    movq    %rax, %rdx
    imulq   -88(%rbp), %rdx      # i * nl
    addq    %rcx, %rdx           # i*nl + j
    shlq    $3, %rdx
    addq    %rdx, %rdi
    movsd   %xmm0, (%rdi)

    incq    %rcx
    cmpq    -88(%rbp), %rcx
    jl      .L3_j

    incq    %rax
    cmpq    -64(%rbp), %rax
    jl      .L3_i

    # Epilogue
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
