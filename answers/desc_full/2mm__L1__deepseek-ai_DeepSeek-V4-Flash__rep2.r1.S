.section .text
.globl mm2
.type mm2, @function

mm2:
    # System V AMD64 ABI
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8  = tmp, r9  = A, stack: B (8), C (16), D (24)
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Load C and D pointers from stack
    mov    16(%rbp), %r10    # C
    mov    24(%rbp), %r11    # D
    mov    8(%rbp), %r15     # B

    # Loop i = 0 .. ni-1
    xor    %r12, %r12        # i = 0

.Lloop_i:
    cmp    %rdi, %r12
    jge    .Lend_i

    # ---- First phase: compute tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----
    xor    %r13, %r13        # j = 0

.Lloop_j_tmp:
    cmp    %rsi, %r13
    jge    .Lend_j_tmp

    vxorpd %ymm2, %ymm2, %ymm2   # accumulator = 0.0
    xor    %rax, %rax          # k = 0

.Lloop_k_tmp:
    cmp    %rdx, %rax
    jge    .Lend_k_tmp

    # Compute A[i][k] index = i*nk + k
    mov    %r12, %rcx
    imul   %rdx, %rcx
    add    %rax, %rcx
    movsd  (%r9,%rcx,8), %xmm3   # A[i][k]

    # Compute B[k][j] index = k*nj + j
    mov    %rax, %rcx
    imul   %rsi, %rcx
    add    %r13, %rcx
    movsd  (%r15,%rcx,8), %xmm4   # B[k][j]

    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm2

    inc    %rax
    jmp    .Lloop_k_tmp

.Lend_k_tmp:
    # tmp[i][j] = alpha * sum
    mulsd  %xmm0, %xmm2
    mov    %r12, %rcx
    imul   %rsi, %rcx
    add    %r13, %rcx
    movsd  %xmm2, (%r8,%rcx,8)

    inc    %r13
    jmp    .Lloop_j_tmp

.Lend_j_tmp:

    # ---- Second phase: D[i][l] = beta*D[i][l] + sum_k tmp[i][k]*C[k][l] ----
    xor    %r13, %r13        # l = 0

.Lloop_l_D:
    cmp    %rcx, %r13
    jge    .Lend_l_D

    vxorpd %ymm2, %ymm2, %ymm2   # accumulator = 0.0
    xor    %rax, %rax          # k = 0

.Lloop_k_D:
    cmp    %rsi, %rax
    jge    .Lend_k_D

    # tmp[i][k] index = i*nj + k
    mov    %r12, %rcx
    imul   %rsi, %rcx
    add    %rax, %rcx
    movsd  (%r8,%rcx,8), %xmm3   # tmp[i][k]

    # C[k][l] index = k*nl + l
    mov    %rax, %r14
    imul   %rcx, %r14        # %r14 = k * nl   (note: %rcx still holds nl)
    add    %r13, %r14
    movsd  (%r10,%r14,8), %xmm4   # C[k][l]

    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm2

    inc    %rax
    jmp    .Lloop_k_D

.Lend_k_D:
    # D[i][l] = beta*D[i][l] + sum
    mov    %r12, %rbx
    imul   %rcx, %rbx        # %rbx = i*nl
    add    %r13, %rbx
    movsd  (%r11,%rbx,8), %xmm3    # D[i][l]
    mulsd  %xmm1, %xmm3            # beta*D[i][l]
    addsd  %xmm2, %xmm3            # + sum
    movsd  %xmm3, (%r11,%rbx,8)

    inc    %r13
    jmp    .Lloop_l_D

.Lend_l_D:

    inc    %r12
    jmp    .Lloop_i

.Lend_i:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size mm2, .-mm2
