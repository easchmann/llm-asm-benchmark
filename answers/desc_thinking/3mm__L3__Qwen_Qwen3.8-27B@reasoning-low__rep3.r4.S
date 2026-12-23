    .section .text
    .globl mm3
    .type mm3, @function

    .cfi_startproc

mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $96, %rsp

    # Save all 12 arguments to local stack slots
    # At this point, %rbp points to saved rbp.
    # Return address is at 8(%rbp), so stack args start at 16(%rbp).
    mov    %rdi,    0(%rsp)      # ni
    mov    %rsi,    8(%rsp)      # nj
    mov    %rdx,   16(%rsp)      # nk
    mov    %rcx,   24(%rsp)      # nl
    mov    %r8,    32(%rsp)      # nm
    mov    %r9,    40(%rsp)      # E
    mov    16(%rbp), %rax        # A
    mov    %rax,   48(%rsp)
    mov    24(%rbp), %rax        # B
    mov    %rax,   56(%rsp)
    mov    32(%rbp), %rax        # F
    mov    %rax,   64(%rsp)
    mov    40(%rbp), %rax        # C
    mov    %rax,   72(%rsp)
    mov    48(%rbp), %rax        # D
    mov    %rax,   80(%rsp)
    mov    56(%rbp), %rax        # G
    mov    %rax,   88(%rsp)

    # ==========================================================
    # Matmul 1: E[ni x nj] = A[ni x nk] * B[nk x nj]
    #   M=ni, K=nk, N=nj
    # ==========================================================
    mov    0(%rsp),  %r12       # M = ni
    mov    16(%rsp), %r13       # K = nk
    mov    8(%rsp),  %r14       # N = nj
    mov    %r14, %r15
    shl    $3, %r15             # r15 = N*8 (B row stride)
    mov    48(%rsp), %r8        # A base
    mov    56(%rsp), %r9        # B base
    mov    40(%rsp), %rbx       # E base (result)

    xor    %r11, %r11           # i = 0
.L1_i:
    mov    %r11, %rcx
    imul   %r13, %rcx
    shl    $3, %rcx
    add    %r8, %rcx
    mov    %rcx, %rsi           # rsi = &A[i][0]

    mov    %r11, %rcx
    imul   %r14, %rcx
    shl    $3, %rcx
    add    %rbx, %rcx
    mov    %rcx, %rdi           # rdi = &E[i][0]

    xor    %rcx, %rcx           # j = 0
.L1_j:
    xorps  %xmm0, %xmm0         # acc = 0
    mov    %rsi, %rax           # rax = &A[i][0]
    lea    (%r9, %rcx, 8), %rdx # rdx = &B[0][j]
    xor    %r10, %r10           # t = 0
.L1_t:
    movsd  (%rax), %xmm1
    mulsd  (%rdx), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rax
    add    %r15, %rdx
    inc    %r10
    cmp    %r13, %r10
    jne    .L1_t
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    inc    %rcx
    cmp    %r14, %rcx
    jne    .L1_j
    inc    %r11
    cmp    %r12, %r11
    jne    .L1_i

    # ==========================================================
    # Matmul 2: F[nj x nl] = C[nj x nm] * D[nm x nl]
    #   M=nj, K=nm, N=nl
    # ==========================================================
    mov    8(%rsp),  %r12       # M = nj
    mov    32(%rsp), %r13       # K = nm
    mov    24(%rsp), %r14       # N = nl
    mov    %r14, %r15
    shl    $3, %r15             # r15 = N*8
    mov    72(%rsp), %r8        # C base
    mov    80(%rsp), %r9        # D base
    mov    64(%rsp), %rbx       # F base (result)

    xor    %r11, %r11
.L2_i:
    mov    %r11, %rcx
    imul   %r13, %rcx
    shl    $3, %rcx
    add    %r8, %rcx
    mov    %rcx, %rsi

    mov    %r11, %rcx
    imul   %r14, %rcx
    shl    $3, %rcx
    add    %rbx, %rcx
    mov    %rcx, %rdi

    xor    %rcx, %rcx
.L2_j:
    xorps  %xmm0, %xmm0
    mov    %rsi, %rax
    lea    (%r9, %rcx, 8), %rdx
    xor    %r10, %r10
.L2_t:
    movsd  (%rax), %xmm1
    mulsd  (%rdx), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rax
    add    %r15, %rdx
    inc    %r10
    cmp    %r13, %r10
    jne    .L2_t
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    inc    %rcx
    cmp    %r14, %rcx
    jne    .L2_j
    inc    %r11
    cmp    %r12, %r11
    jne    .L2_i

    # ==========================================================
    # Matmul 3: G[ni x nl] = E[ni x nj] * F[nj x nl]
    #   M=ni, K=nj, N=nl
    # ==========================================================
    mov    0(%rsp),  %r12       # M = ni
    mov    8(%rsp),  %r13       # K = nj
    mov    24(%rsp), %r14       # N = nl
    mov    %r14, %r15
    shl    $3, %r15             # r15 = N*8
    mov    40(%rsp), %r8        # E base
    mov    64(%rsp), %r9        # F base
    mov    88(%rsp), %rbx       # G base (result)

    xor    %r11, %r11
.L3_i:
    mov    %r11, %rcx
    imul   %r13, %rcx
    shl    $3, %rcx
    add    %r8, %rcx
    mov    %rcx, %rsi

    mov    %r11, %rcx
    imul   %r14, %rcx
    shl    $3, %rcx
    add    %rbx, %rcx
    mov    %rcx, %rdi

    xor    %rcx, %rcx
.L3_j:
    xorps  %xmm0, %xmm0
    mov    %rsi, %rax
    lea    (%r9, %rcx, 8), %rdx
    xor    %r10, %r10
.L3_t:
    movsd  (%rax), %xmm1
    mulsd  (%rdx), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rax
    add    %r15, %rdx
    inc    %r10
    cmp    %r13, %r10
    jne    .L3_t
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    inc    %rcx
    cmp    %r14, %rcx
    jne    .L3_j
    inc    %r11
    cmp    %r12, %r11
    jne    .L3_i

    # Epilogue
    leave
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .cfi_endproc
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
