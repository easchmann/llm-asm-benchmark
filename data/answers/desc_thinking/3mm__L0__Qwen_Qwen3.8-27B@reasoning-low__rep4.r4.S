.globl mm3
.type mm3, @function

.text
mm3:
    # At entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+0]=A, [rsp+8]=B, [rsp+16]=F, [rsp+24]=C, [rsp+32]=D, [rsp+40]=G

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Store sizes on stack
    movq    %rdi,  -8(%rbp)      # ni
    movq    %rsi,  -16(%rbp)     # nj
    movq    %rdx,  -24(%rbp)     # nk
    movq    %rcx,  -32(%rbp)     # nl
    movq    %r8,   -40(%rbp)     # nm

    # Load pointer arguments into callee-saved regs and temps
    movq    %r9,       %r11      # E
    movq    48(%rbp),  %r12      # A
    movq    56(%rbp),  %r13      # B
    movq    64(%rbp),  %r14      # F
    movq    72(%rbp),  %r15      # C
    movq    80(%rbp),  %rbx      # D
    movq    88(%rbp),  %r10      # G

    # ============================================================
    # Matmul 1: E[i][j] = sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, E is ni x nj
    # A row stride = nk*8 bytes, B col stride = nj*8 bytes
    # ============================================================
    xorq    %rax, %rax           # i = 0
.L1_i:
    # rsi = &A[i][0]
    movq    %r12, %rsi
    movq    %rax, %rdx
    imulq   -24(%rbp), %rdx      # i * nk
    shlq    $3, %rdx
    addq    %rdx, %rsi

    xorq    %rcx, %rcx           # j = 0
.L1_j:
    # rdi = &B[0][j] = B + j*8
    movq    %r13, %rdi
    movq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rdi

    # Inner k-loop
    movq    %rsi, %r8            # r8 = pointer into A row
    xorpd   %xmm0, %xmm0         # acc = 0.0
    movq    -24(%rbp), %rdx      # k count = nk
    movq    -16(%rbp), %r9
    shlq    $3, %r9              # r9 = nj*8 (B col stride)

.L1_k:
    movsd   (%r8), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    %r9, %rdi
    decq    %rdx
    jnz     .L1_k

    # Store E[i*nj + j]
    movq    %r11, %rdi
    movq    %rax, %rdx
    imulq   -16(%rbp), %rdx      # i * nj
    addq    %rcx, %rdx           # + j
    shlq    $3, %rdx
    addq    %rdx, %rdi
    movsd   %xmm0, (%rdi)

    incq    %rcx
    cmpq    -16(%rbp), %rcx
    jl      .L1_j

    incq    %rax
    cmpq    -8(%rbp), %rax
    jl      .L1_i

    # ============================================================
    # Matmul 2: F[i][j] = sum_k C[i][k] * D[k][j]
    # C is nj x nm, D is nm x nl, F is nj x nl
    # C row stride = nm*8 bytes, D col stride = nl*8 bytes
    # ============================================================
    xorq    %rax, %rax           # i = 0
.L2_i:
    # rsi = &C[i][0]
    movq    %r15, %rsi
    movq    %rax, %rdx
    imulq   -40(%rbp), %rdx      # i * nm
    shlq    $3, %rdx
    addq    %rdx, %rsi

    xorq    %rcx, %rcx           # j = 0
.L2_j:
    # rdi = &D[0][j] = D + j*8
    movq    %rbx, %rdi
    movq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rdi

    # Inner k-loop
    movq    %rsi, %r8            # r8 = pointer into C row
    xorpd   %xmm0, %xmm0         # acc = 0.0
    movq    -40(%rbp), %rdx      # k count = nm
    movq    -32(%rbp), %r9
    shlq    $3, %r9              # r9 = nl*8 (D col stride)

.L2_k:
    movsd   (%r8), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    %r9, %rdi
    decq    %rdx
    jnz     .L2_k

    # Store F[i*nl + j]
    movq    %r14, %rdi
    movq    %rax, %rdx
    imulq   -32(%rbp), %rdx      # i * nl
    addq    %rcx, %rdx           # + j
    shlq    $3, %rdx
    addq    %rdx, %rdi
    movsd   %xmm0, (%rdi)

    incq    %rcx
    cmpq    -32(%rbp), %rcx
    jl      .L2_j

    incq    %rax
    cmpq    -16(%rbp), %rax
    jl      .L2_i

    # ============================================================
    # Matmul 3: G[i][j] = sum_k E[i][k] * F[k][j]
    # E is ni x nj, F is nj x nl, G is ni x nl
    # E row stride = nj*8 bytes, F col stride = nl*8 bytes
    # ============================================================
    xorq    %rax, %rax           # i = 0
.L3_i:
    # rsi = &E[i][0]
    movq    %r11, %rsi
    movq    %rax, %rdx
    imulq   -16(%rbp), %rdx      # i * nj
    shlq    $3, %rdx
    addq    %rdx, %rsi

    xorq    %rcx, %rcx           # j = 0
.L3_j:
    # rdi = &F[0][j] = F + j*8
    movq    %r14, %rdi
    movq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rdi

    # Inner k-loop
    movq    %rsi, %r8            # r8 = pointer into E row
    xorpd   %xmm0, %xmm0         # acc = 0.0
    movq    -16(%rbp), %rdx      # k count = nj
    movq    -32(%rbp), %r9
    shlq    $3, %r9              # r9 = nl*8 (F col stride)

.L3_k:
    movsd   (%r8), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    %r9, %rdi
    decq    %rdx
    jnz     .L3_k

    # Store G[i*nl + j]
    movq    %r10, %rdi
    movq    %rax, %rdx
    imulq   -32(%rbp), %rdx      # i * nl
    addq    %rcx, %rdx           # + j
    shlq    $3, %rdx
    addq    %rdx, %rdi
    movsd   %xmm0, (%rdi)

    incq    %rcx
    cmpq    -32(%rbp), %rcx
    jl      .L3_j

    incq    %rax
    cmpq    -8(%rbp), %rax
    jl      .L3_i

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
