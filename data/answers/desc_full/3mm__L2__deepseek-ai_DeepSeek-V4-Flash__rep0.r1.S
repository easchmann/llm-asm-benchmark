    .text
    .globl mm3
    .type mm3, @function

mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $64, %rsp

    # Arguments:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
    # %r9 = E, 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F
    # 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

    # Store parameters on stack (callee-saved for safety)
    mov    %rdi, -8(%rbp)      # ni
    mov    %rsi, -16(%rbp)     # nj
    mov    %rdx, -24(%rbp)     # nk
    mov    %rcx, -32(%rbp)     # nl
    mov    %r8,  -40(%rbp)     # nm
    mov    %r9,  -48(%rbp)     # E
    mov    16(%rbp), %rax
    mov    %rax, -56(%rbp)     # A
    mov    24(%rbp), %rax
    mov    %rax, -64(%rbp)     # B
    # We'll compute F in-place later, F is at 32(%rbp)
    # For now, store F pointer
    mov    32(%rbp), %rax
    mov    %rax, -72(%rbp)     # F
    mov    40(%rbp), %rax
    mov    %rax, -80(%rbp)     # C
    mov    48(%rbp), %rax
    mov    %rax, -88(%rbp)     # D
    mov    56(%rbp), %rax
    mov    %rax, -96(%rbp)     # G

    # --- Compute E = A * B ---
    # E is ni x nj
    mov    -8(%rbp), %rax      # ni
    imul   -16(%rbp), %rax     # ni*nj
    test   %rax, %rax
    jle    .Lcompute_F

    mov    $0, %r12            # i = 0 (use r12 as loop counter, will restore)
    .Li_loop_E:
    mov    $0, %r13            # j = 0 (use r13 as loop counter)
    .Lj_loop_E:
    # index = i*nj + j
    mov    -16(%rbp), %rax
    imul   %r12, %rax          # i*nj
    add    %r13, %rax
    shl    $3, %rax
    mov    -48(%rbp), %r14     # E pointer
    lea    (%r14,%rax), %r10   # &E[i,j]

    xorpd  %xmm0, %xmm0

    mov    $0, %r15            # k = 0
    .Lk_loop_E:
    # load A[i,k]
    mov    -24(%rbp), %rax     # nk
    imul   %r12, %rax          # i*nk
    add    %r15, %rax
    shl    $3, %rax
    mov    -56(%rbp), %r11     # A
    movsd  (%r11,%rax), %xmm1

    # load B[k,j]
    mov    -16(%rbp), %rax     # nj
    imul   %r15, %rax          # k*nj
    add    %r13, %rax
    shl    $3, %rax
    mov    -64(%rbp), %r11     # B
    movsd  (%r11,%rax), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %r15
    mov    -24(%rbp), %rax
    cmp    %rax, %r15
    jl     .Lk_loop_E

    movsd  %xmm0, (%r10)

    inc    %r13
    mov    -16(%rbp), %rax
    cmp    %rax, %r13
    jl     .Lj_loop_E

    inc    %r12
    mov    -8(%rbp), %rax
    cmp    %rax, %r12
    jl     .Li_loop_E

.Lcompute_F:
    # --- Compute F = C * D ---
    # F is nj x nl
    mov    -16(%rbp), %rax     # nj
    imul   -32(%rbp), %rax     # nj*nl
    test   %rax, %rax
    jle    .Lcompute_G

    mov    $0, %r12            # i = 0 (for F rows = nj)
    .Li_loop_F:
    mov    $0, %r13            # j = 0 (for F cols = nl)
    .Lj_loop_F:
    # index = i*nl + j
    mov    -32(%rbp), %rax
    imul   %r12, %rax          # i*nl
    add    %r13, %rax
    shl    $3, %rax
    mov    -72(%rbp), %r14     # F pointer
    lea    (%r14,%rax), %r10   # &F[i,j]

    xorpd  %xmm0, %xmm0

    mov    $0, %r15            # m = 0
    .Lm_loop_F:
    # load C[i,m]
    mov    -40(%rbp), %rax     # nm
    imul   %r12, %rax          # i*nm
    add    %r15, %rax
    shl    $3, %rax
    mov    -80(%rbp), %r11     # C
    movsd  (%r11,%rax), %xmm1

    # load D[m,j]
    mov    -32(%rbp), %rax     # nl
    imul   %r15, %rax          # m*nl
    add    %r13, %rax
    shl    $3, %rax
    mov    -88(%rbp), %r11     # D
    movsd  (%r11,%rax), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %r15
    mov    -40(%rbp), %rax
    cmp    %rax, %r15
    jl     .Lm_loop_F

    movsd  %xmm0, (%r10)

    inc    %r13
    mov    -32(%rbp), %rax
    cmp    %rax, %r13
    jl     .Lj_loop_F

    inc    %r12
    mov    -16(%rbp), %rax
    cmp    %rax, %r12
    jl     .Li_loop_F

.Lcompute_G:
    # --- Compute G = E * F ---
    # G is ni x nl
    mov    -8(%rbp), %rax      # ni
    imul   -32(%rbp), %rax     # ni*nl
    test   %rax, %rax
    jle    .Ldone

    mov    $0, %r12            # i = 0
    .Li_loop_G:
    mov    $0, %r13            # j = 0
    .Lj_loop_G:
    # index = i*nl + j
    mov    -32(%rbp), %rax
    imul   %r12, %rax
    add    %r13, %rax
    shl    $3, %rax
    mov    -96(%rbp), %r14     # G pointer
    lea    (%r14,%rax), %r10   # &G[i,j]

    xorpd  %xmm0, %xmm0

    mov    $0, %r15            # k = 0
    .Lk_loop_G:
    # load E[i,k]
    mov    -16(%rbp), %rax
    imul   %r12, %rax          # i*nj
    add    %r15, %rax
    shl    $3, %rax
    mov    -48(%rbp), %r11     # E
    movsd  (%r11,%rax), %xmm1

    # load F[k,j]
    mov    -32(%rbp), %rax
    imul   %r15, %rax          # k*nl
    add    %r13, %rax
    shl    $3, %rax
    mov    -72(%rbp), %r11     # F
    movsd  (%r11,%rax), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %r15
    mov    -16(%rbp), %rax
    cmp    %rax, %r15
    jl     .Lk_loop_G

    movsd  %xmm0, (%r10)

    inc    %r13
    mov    -32(%rbp), %rax
    cmp    %rax, %r13
    jl     .Lj_loop_G

    inc    %r12
    mov    -8(%rbp), %rax
    cmp    %rax, %r12
    jl     .Li_loop_G

.Ldone:
    add    $64, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm3, .-mm3
