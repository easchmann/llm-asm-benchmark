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
    sub    $8, %rsp

    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E
    # 16(%rbp) = A
    # 24(%rbp) = B
    # 32(%rbp) = F
    # 40(%rbp) = C
    # 48(%rbp) = D
    # 56(%rbp) = G

    # Store parameters in callee-saved registers (some we use as scratch)
    mov    %rdi, %r12         # ni
    mov    %rsi, %r13         # nj
    mov    %rdx, %r14         # nk
    mov    %rcx, %r15         # nl
    mov    %r8,  %rbx         # nm

    mov    16(%rbp), %rax     # A
    mov    %rax, -56(%rbp)
    mov    24(%rbp), %rax     # B
    mov    %rax, -48(%rbp)
    mov    32(%rbp), %rax     # F
    mov    %rax, -40(%rbp)
    mov    40(%rbp), %rax     # C
    mov    %rax, -32(%rbp)
    mov    48(%rbp), %rax     # D
    mov    %rax, -24(%rbp)
    mov    56(%rbp), %rax     # G
    mov    %rax, -16(%rbp)

    # We'll compute:
    # 1. E = A * B   (ni x nk times nk x nj -> ni x nj)
    # 2. F = C * D   (nj x nm times nm x nl -> nj x nl)
    # 3. G = E * F   (ni x nj times nj x nl -> ni x nl)

    # --- Compute E = A * B ---
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j]
    
    mov    %r12, %rax          # ni
    imul   %r13, %rax          # ni*nj = total elements in E
    test   %rax, %rax
    jle    .Lcompute_F         # if 0, skip (shouldn't happen per spec)

    xor    %ecx, %ecx          # i = 0
.Li_loop_E:
    xor    %edx, %edx          # j = 0
.Lj_loop_E:
    # compute index = i*nj + j
    mov    %r13, %rax
    imul   %rcx, %rax          # i*nj
    add    %rdx, %rax          # + j
    shl    $3, %rax            # *8 for doubles
    lea    (%r9,%rax), %r10    # &E[i,j]

    # zero accumulator
    xorpd  %xmm0, %xmm0

    # inner loop over k
    xor    %r8d, %r8d          # k = 0
.Lk_loop_E:
    # load A[i,k]
    mov    %r14, %rax          # nk
    imul   %rcx, %rax          # i*nk
    add    %r8, %rax
    shl    $3, %rax
    mov    -56(%rbp), %r11     # A
    movsd  (%r11,%rax), %xmm1

    # load B[k,j]
    mov    %r13, %rax          # nj
    imul   %r8, %rax           # k*nj
    add    %rdx, %rax
    shl    $3, %rax
    mov    -48(%rbp), %r11     # B
    movsd  (%r11,%rax), %xmm2

    # FMA
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %r8
    cmp    %r14, %r8
    jl     .Lk_loop_E

    # store to E[i,j]
    movsd  %xmm0, (%r10)

    inc    %rdx
    cmp    %r13, %rdx
    jl     .Lj_loop_E

    inc    %rcx
    cmp    %r12, %rcx
    jl     .Li_loop_E

.Lcompute_F:
    # --- Compute F = C * D ---
    # F is nj x nl
    # For each i in [0, nj):
    #   For each j in [0, nl):
    #     F[i,j] = sum_{m=0}^{nm-1} C[i,m] * D[m,j]

    mov    %r13, %rax          # nj
    imul   %r15, %rax          # nj*nl = total elements in F
    test   %rax, %rax
    jle    .Lcompute_G

    xor    %ecx, %ecx          # i = 0 (for F rows = nj)
.Li_loop_F:
    xor    %edx, %edx          # j = 0 (for F cols = nl)
.Lj_loop_F:
    # index = i*nl + j
    mov    %r15, %rax
    imul   %rcx, %rax          # i*nl
    add    %rdx, %rax
    shl    $3, %rax
    mov    -40(%rbp), %r8      # F
    lea    (%r8,%rax), %r10    # &F[i,j]

    xorpd  %xmm0, %xmm0

    xor    %r8d, %r8d          # m = 0
.Lm_loop_F:
    # load C[i,m]
    mov    %rbx, %rax          # nm
    imul   %rcx, %rax          # i*nm
    add    %r8, %rax
    shl    $3, %rax
    mov    -32(%rbp), %r11     # C
    movsd  (%r11,%rax), %xmm1

    # load D[m,j]
    mov    %r15, %rax          # nl
    imul   %r8, %rax           # m*nl
    add    %rdx, %rax
    shl    $3, %rax
    mov    -24(%rbp), %r11     # D
    movsd  (%r11,%rax), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %r8
    cmp    %rbx, %r8
    jl     .Lm_loop_F

    movsd  %xmm0, (%r10)

    inc    %rdx
    cmp    %r15, %rdx
    jl     .Lj_loop_F

    inc    %rcx
    cmp    %r13, %rcx
    jl     .Li_loop_F

.Lcompute_G:
    # --- Compute G = E * F ---
    # G is ni x nl
    # For each i in [0, ni):
    #   For each j in [0, nl):
    #     G[i,j] = sum_{k=0}^{nj-1} E[i,k] * F[k,j]

    # E is at %r9, F is at -40(%rbp), G is at -16(%rbp)

    mov    %r12, %rax
    imul   %r15, %rax          # ni*nl
    test   %rax, %rax
    jle    .Ldone

    xor    %ecx, %ecx          # i = 0
.Li_loop_G:
    xor    %edx, %edx          # j = 0
.Lj_loop_G:
    # index = i*nl + j
    mov    %r15, %rax
    imul   %rcx, %rax
    add    %rdx, %rax
    shl    $3, %rax
    mov    -16(%rbp), %r8      # G
    lea    (%r8,%rax), %r10   # &G[i,j]

    xorpd  %xmm0, %xmm0

    xor    %r8d, %r8d          # k = 0
.Lk_loop_G:
    # load E[i,k]
    mov    %r13, %rax
    imul   %rcx, %rax          # i*nj
    add    %r8, %rax
    shl    $3, %rax
    lea    (%r9,%rax), %r11    # E[i,k]
    movsd  (%r11), %xmm1

    # load F[k,j]
    mov    %r15, %rax
    imul   %r8, %rax           # k*nl
    add    %rdx, %rax
    shl    $3, %rax
    mov    -40(%rbp), %r11     # F
    movsd  (%r11,%rax), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %r8
    cmp    %r13, %r8
    jl     .Lk_loop_G

    movsd  %xmm0, (%r10)

    inc    %rdx
    cmp    %r15, %rdx
    jl     .Lj_loop_G

    inc    %rcx
    cmp    %r12, %rcx
    jl     .Li_loop_G

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm3, .-mm3
