    .section .text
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
    sub    $48, %rsp

    # Save scalar parameters to stack locals
    mov    %rdi,  0(%rsp)    # ni
    mov    %rsi,  8(%rsp)    # nj
    mov    %rdx, 16(%rsp)    # nk
    mov    %rcx, 24(%rsp)    # nl
    mov    %r8,   32(%rsp)   # nm
    mov    %r9,   40(%rsp)   # E

    # Pointer args via rbp:
    #   [rbp+16]=A  [rbp+24]=B  [rbp+32]=F
    #   [rbp+40]=C  [rbp+48]=D  [rbp+56]=G

    # ==========================================================
    # MATMUL 1: E[ni x nj] = A[ni x nk] * B[nk x nj]
    #   M=ni, K=nk, N=nj
    # ==========================================================
    mov    0(%rsp),  %r12   # M = ni
    mov    16(%rsp), %r13   # K = nk
    mov    8(%rsp),  %r15   # N = nj
    mov    16(%rbp), %r8    # mat1 = A
    mov    24(%rbp), %r9    # mat2 = B
    mov    40(%rsp), %rax   # result = E

    mov    %r15, %rbx
    shl    $3, %rbx         # rbx = N*8 (mat2 column stride)
    xor    %r11, %r11      # i = 0
.L1_i:
    mov    %r11, %rcx
    imul   %r13, %rcx
    shl    $3, %rcx
    add    %r8, %rcx
    mov    %rcx, %rsi      # rsi = &A[i*nk]
    mov    %r11, %rcx
    imul   %r15, %rcx
    shl    $3, %rcx
    add    %rax, %rcx
    mov    %rcx, %rdi      # rdi = &E[i*nj]
    xor    %r10, %r10      # j = 0
.L1_j:
    xorps  %xmm0, %xmm0
    mov    %rsi, %rcx
    lea    (%r9, %r10, 8), %rdx
    xor    %r14, %r14      # t = 0
.L1_t:
    movsd  (%rcx), %xmm1
    mulsd  (%rdx), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rcx
    add    %rbx, %rdx
    inc    %r14
    cmp    %r13, %r14
    jne    .L1_t
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    inc    %r10
    cmp    %r15, %r10
    jne    .L1_j
    inc    %r11
    cmp    %r12, %r11
    jne    .L1_i

    # ==========================================================
    # MATMUL 2: F[nj x nl] = C[nj x nm] * D[nm x nl]
    #   M=nj, K=nm, N=nl
    # ==========================================================
    mov    8(%rsp),  %r12   # M = nj
    mov    32(%rsp), %r13   # K = nm
    mov    24(%rsp), %r15   # N = nl
    mov    40(%rbp), %r8    # mat1 = C
    mov    48(%rbp), %r9    # mat2 = D
    mov    32(%rbp), %rax   # result = F

    mov    %r15, %rbx
    shl    $3, %rbx
    xor    %r11, %r11
.L2_i:
    mov    %r11, %rcx
    imul   %r13, %rcx
    shl    $3, %rcx
    add    %r8, %rcx
    mov    %rcx, %rsi
    mov    %r11, %rcx
    imul   %r15, %rcx
    shl    $3, %rcx
    add    %rax, %rcx
    mov    %rcx, %rdi
    xor    %r10, %r10
.L2_j:
    xorps  %xmm0, %xmm0
    mov    %rsi, %rcx
    lea    (%r9, %r10, 8), %rdx
    xor    %r14, %r14
.L2_t:
    movsd  (%rcx), %xmm1
    mulsd  (%rdx), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rcx
    add    %rbx, %rdx
    inc    %r14
    cmp    %r13, %r14
    jne    .L2_t
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    inc    %r10
    cmp    %r15, %r10
    jne    .L2_j
    inc    %r11
    cmp    %r12, %r11
    jne    .L2_i

    # ==========================================================
    # MATMUL 3: G[ni x nl] = E[ni x nj] * F[nj x nl]
    #   M=ni, K=nj, N=nl
    # ==========================================================
    mov    0(%rsp),  %r12   # M = ni
    mov    8(%rsp),  %r13   # K = nj
    mov    24(%rsp), %r15   # N = nl
    mov    40(%rsp), %r8    # mat1 = E
    mov    32(%rbp), %r9    # mat2 = F
    mov    56(%rbp), %rax   # result = G

    mov    %r15, %rbx
    shl    $3, %rbx
    xor    %r11, %r11
.L3_i:
    mov    %r11, %rcx
    imul   %r13, %rcx
    shl    $3, %rcx
    add    %r8, %rcx
    mov    %rcx, %rsi
    mov    %r11, %rcx
    imul   %r15, %rcx
    shl    $3, %rcx
    add    %rax, %rcx
    mov    %rcx, %rdi
    xor    %r10, %r10
.L3_j:
    xorps  %xmm0, %xmm0
    mov    %rsi, %rcx
    lea    (%r9, %r10, 8), %rdx
    xor    %r14, %r14
.L3_t:
    movsd  (%rcx), %xmm1
    mulsd  (%rdx), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rcx
    add    %rbx, %rdx
    inc    %r14
    cmp    %r13, %r14
    jne    .L3_t
    movsd  %xmm0, (%rdi)
    add    $8, %rdi
    inc    %r10
    cmp    %r15, %r10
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

    .size mm3, .-mm3
