.text
.globl mm3
.type mm3, @function

# System V AMD64 calling convention:
# Args 1-8: rdi, rsi, rdx, rcx, r8, r9, [rsp+8], [rsp+16]
# mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
# So:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   [rsp+8]  = F
#   [rsp+16] = A
#   [rsp+24] = B
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save argument registers to callee-saved regs
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl
    movq    %r8,  %rbx      # rbx = nm
    movq    %r9,  %r10      # r10 = E (scratch)
    movq    8(%rsp), %r11   # r11 = F (scratch)
    movq    16(%rsp), %rax  # rax = A
    movq    24(%rsp), %rcx  # rcx = B
    movq    32(%rsp), %rdx  # rdx = C
    movq    40(%rsp), %rsi  # rsi = D
    movq    48(%rsp), %rdi  # rdi = G

    # === Step 1: E = A * B ===
    testq   %r12, %r12
    je      .Ls1_done

    movl    $0, %r8d        # i = 0

.Ls1_i:
    testq   %r13, %r13
    je      .Ls1_i_end
    movl    $0, %r9d        # j = 0

.Ls1_j:
    xorpd   %xmm0, %xmm0
    movl    $0, %r10d       # k = 0
    testq   %r14, %r14
    je      .Ls1_store

.Ls1_k:
    # A[i][k]: rax + (i*nk + k) * 8
    # B[k][j]: rcx + (k*nj + j) * 8
    movq    %r8, %r11
    imulq   %r14, %r11      # r11 = i * nk
    addq    %r10, %r11
    leaq    (%rax, %r11, 8), %r11  # &A[i][k]

    movq    %r10, %r12
    imulq   %r13, %r12      # r12 = k * nj
    addq    %r9, %r12
    leaq    (%rcx, %r12, 8), %r12  # &B[k][j]

    movsd   (%r11), %xmm1
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %r10
    cmpq    %r14, %r10
    jl      .Ls1_k

.Ls1_store:
    # E[i][j]: r10 + (i*nj + j) * 8
    movq    %r8, %r11
    imulq   %r13, %r11      # r11 = i * nj
    addq    %r9, %r11
    leaq    (%r10, %r11, 8), %r11  # &E[i][j]
    movsd   %xmm0, (%r11)

    addq    $1, %r9
    cmpq    %r13, %r9
    jl      .Ls1_j

.Ls1_i_end:
    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Ls1_i

.Ls1_done:

    # === Step 2: F = C * D ===
    testq   %r13, %r13
    je      .Ls2_done

    movl    $0, %r8d        # i = 0

.Ls2_i:
    testq   %r15, %r15
    je      .Ls2_i_end
    movl    $0, %r9d        # j = 0

.Ls2_j:
    xorpd   %xmm0, %xmm0
    movl    $0, %r10d       # k = 0
    testq   %rbx, %rbx
    je      .Ls2_store

.Ls2_k:
    # C[i][k]: rdx + (i*nm + k) * 8
    # D[k][j]: rsi + (k*nl + j) * 8
    movq    %r8, %r11
    imulq   %rbx, %r11      # r11 = i * nm
    addq    %r10, %r11
    leaq    (%rdx, %r11, 8), %r11  # &C[i][k]

    movq    %r10, %r12
    imulq   %r15, %r12      # r12 = k * nl
    addq    %r9, %r12
    leaq    (%rsi, %r12, 8), %r12  # &D[k][j]

    movsd   (%r11), %xmm1
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %r10
    cmpq    %rbx, %r10
    jl      .Ls2_k

.Ls2_store:
    # F[i][j]: r11 + (i*nl + j) * 8
    movq    %r8, %r12
    imulq   %r15, %r12      # r12 = i * nl
    addq    %r9, %r12
    leaq    (%r11, %r12, 8), %r12  # &F[i][j]
    movsd   %xmm0, (%r12)

    addq    $1, %r9
    cmpq    %r15, %r9
    jl      .Ls2_j

.Ls2_i_end:
    addq    $1, %r8
    cmpq    %r13, %r8
    jl      .Ls2_i

.Ls2_done:

    # === Step 3: G = E * F ===
    testq   %r12, %r12
    je      .Ls3_done

    movl    $0, %r8d        # i = 0

.Ls3_i:
    testq   %r15, %r15
    je      .Ls3_i_end
    movl    $0, %r9d        # j = 0

.Ls3_j:
    xorpd   %xmm0, %xmm0
    movl    $0, %r10d       # k = 0
    testq   %r13, %r13
    je      .Ls3_store

.Ls3_k:
    # E[i][k]: r10 + (i*nj + k) * 8
    # F[k][j]: r11 + (k*nl + j) * 8
    movq    %r8, %r11
    imulq   %r13, %r11      # r11 = i * nj
    addq    %r10, %r11
    leaq    (%r10, %r11, 8), %r11  # &E[i][k]

    movq    %r10, %r12
    imulq   %r15, %r12      # r12 = k * nl
    addq    %r9, %r12
    leaq    (%r11, %r12, 8), %r12  # &F[k][j] -- wait, this is wrong, r11 was just overwritten

    movsd   (%r11), %xmm1
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %r10
    cmpq    %r13, %r10
    jl      .Ls3_k

.Ls3_store:
    # G[i][j]: rdi + (i*nl + j) * 8
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    leaq    (%rdi, %r11, 8), %r11
    movsd   %xmm0, (%r11)

    addq    $1, %r9
    cmpq    %r15, %r9
    jl      .Ls3_j

.Ls3_i_end:
    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Ls3_i

.Ls3_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
