.section .text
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
    subq    $64, %rsp

    # Save scalar arguments to callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8,  %rbx      # nm

    # Save pointer arguments to stack locals
    # 0(%rsp)  = A
    # 8(%rsp)  = B
    # 16(%rsp) = E
    # 24(%rsp) = F
    # 32(%rsp) = C
    # 40(%rsp) = D
    # 48(%rsp) = G
    movq    %r9,      16(%rsp)
    movq    16(%rbp), 0(%rsp)
    movq    24(%rbp), 8(%rsp)
    movq    32(%rbp), 24(%rsp)
    movq    40(%rbp), 32(%rsp)
    movq    48(%rbp), 40(%rsp)
    movq    56(%rbp), 48(%rsp)

    # ============================================================
    # Phase 1: E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ============================================================
    xorq    %rdi, %rdi          # i = 0
.Lp1_i:
    cmpq    %r12, %rdi
    jge     .Lp1_done
    # rsi = &A[i][0] = A + i*nk*8
    movq    0(%rsp), %rax
    movq    %rdi, %rsi
    imulq   %r14, %rsi
    shlq    $3, %rsi
    addq    %rax, %rsi
    # rdx = &E[i][0] = E + i*nj*8
    movq    16(%rsp), %rax
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    shlq    $3, %rdx
    addq    %rax, %rdx
    # r11 = nj*8 (B column stride)
    movq    %r13, %r11
    shlq    $3, %r11
    xorq    %rcx, %rcx          # j = 0
.Lp1_j:
    cmpq    %r13, %rcx
    jge     .Lp1_ine
    # r9 = &B[0][j] = B + j*8
    movq    8(%rsp), %rax
    movq    %rcx, %r9
    shlq    $3, %r9
    addq    %rax, %r9
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax          # k = 0
.Lp1_k:
    cmpq    %r14, %rax
    jge     .Lp1_st
    movsd   (%rsi, %rax, 8), %xmm1   # A[i][k]
    movsd   (%r9), %xmm2              # B[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %r11, %r9                 # advance B pointer by nj*8
    incq    %rax
    jmp     .Lp1_k
.Lp1_st:
    movsd   %xmm0, (%rdx, %rcx, 8)   # E[i][j]
    incq    %rcx
    jmp     .Lp1_j
.Lp1_ine:
    incq    %rdi
    jmp     .Lp1_i
.Lp1_done:

    # ============================================================
    # Phase 2: F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ============================================================
    xorq    %rdi, %rdi          # i = 0
.Lp2_i:
    cmpq    %r13, %rdi
    jge     .Lp2_done
    # rsi = &C[i][0] = C + i*nm*8
    movq    32(%rsp), %rax
    movq    %rdi, %rsi
    imulq   %rbx, %rsi
    shlq    $3, %rsi
    addq    %rax, %rsi
    # rdx = &F[i][0] = F + i*nl*8
    movq    24(%rsp), %rax
    movq    %rdi, %rdx
    imulq   %r15, %rdx
    shlq    $3, %rdx
    addq    %rax, %rdx
    # r11 = nl*8 (D column stride)
    movq    %r15, %r11
    shlq    $3, %r11
    xorq    %rcx, %rcx          # j = 0
.Lp2_j:
    cmpq    %r15, %rcx
    jge     .Lp2_ine
    # r9 = &D[0][j] = D + j*8
    movq    40(%rsp), %rax
    movq    %rcx, %r9
    shlq    $3, %r9
    addq    %rax, %r9
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax          # k = 0
.Lp2_k:
    cmpq    %rbx, %rax
    jge     .Lp2_st
    movsd   (%rsi, %rax, 8), %xmm1   # C[i][k]
    movsd   (%r9), %xmm2              # D[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %r11, %r9                 # advance D pointer by nl*8
    incq    %rax
    jmp     .Lp2_k
.Lp2_st:
    movsd   %xmm0, (%rdx, %rcx, 8)   # F[i][j]
    incq    %rcx
    jmp     .Lp2_j
.Lp2_ine:
    incq    %rdi
    jmp     .Lp2_i
.Lp2_done:

    # ============================================================
    # Phase 3: G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ============================================================
    xorq    %rdi, %rdi          # i = 0
.Lp3_i:
    cmpq    %r12, %rdi
    jge     .Lp3_done
    # rsi = &E[i][0] = E + i*nj*8
    movq    16(%rsp), %rax
    movq    %rdi, %rsi
    imulq   %r13, %rsi
    shlq    $3, %rsi
    addq    %rax, %rsi
    # rdx = &G[i][0] = G + i*nl*8
    movq    48(%rsp), %rax
    movq    %rdi, %rdx
    imulq   %r15, %rdx
    shlq    $3, %rdx
    addq    %rax, %rdx
    # r11 = nl*8 (F column stride)
    movq    %r15, %r11
    shlq    $3, %r11
    xorq    %rcx, %rcx          # j = 0
.Lp3_j:
    cmpq    %r15, %rcx
    jge     .Lp3_ine
    # r9 = &F[0][j] = F + j*8
    movq    24(%rsp), %rax
    movq    %rcx, %r9
    shlq    $3, %r9
    addq    %rax, %r9
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax          # k = 0
.Lp3_k:
    cmpq    %r13, %rax
    jge     .Lp3_st
    movsd   (%rsi, %rax, 8), %xmm1   # E[i][k]
    movsd   (%r9), %xmm2              # F[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %r11, %r9                 # advance F pointer by nl*8
    incq    %rax
    jmp     .Lp3_k
.Lp3_st:
    movsd   %xmm0, (%rdx, %rcx, 8)   # G[i][j]
    incq    %rcx
    jmp     .Lp3_j
.Lp3_ine:
    incq    %rdi
    jmp     .Lp3_i
.Lp3_done:

    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
