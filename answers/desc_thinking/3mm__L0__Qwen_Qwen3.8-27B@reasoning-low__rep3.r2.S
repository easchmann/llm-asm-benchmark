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

    # Assign constants to callee-saved registers
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl
    movq    %r8,  %rbx      # rbx = nm
    movq    %r9,  %r11      # r11 = E pointer (used in phases 1 and 3)

    # ============================================================
    # Phase 1: E[i][j] = sum_k A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ============================================================
    movq    8(%rbp), %r9       # r9 = A base
    movq    %r13, %rax
    shlq    $3, %rax           # rax = nj*8 (B column stride)

    xorq    %rdi, %rdi         # i = 0
.Lp1_i:
    cmpq    %r12, %rdi
    jge     .Lp1_done
    # rsi = &A[i][0]
    movq    %rdi, %rsi
    imulq   %r14, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi
    # rdx = &E[i][0]
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    shlq    $3, %rdx
    addq    %r11, %rdx
    xorq    %r8, %r8           # j = 0
.Lp1_j:
    cmpq    %r13, %r8
    jge     .Lp1_ine
    # rcx = &B[0][j]
    movq    16(%rbp), %rcx
    leaq    (%rcx, %r8, 8), %rcx
    xorpd   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.Lp1_k:
    cmpq    %r14, %r10
    jge     .Lp1_st
    movsd   (%rsi, %r10, 8), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rcx
    incq    %r10
    jmp     .Lp1_k
.Lp1_st:
    movsd   %xmm0, (%rdx, %r8, 8)
    incq    %r8
    jmp     .Lp1_j
.Lp1_ine:
    incq    %rdi
    jmp     .Lp1_i
.Lp1_done:

    # ============================================================
    # Phase 2: F[i][j] = sum_k C[i][k] * D[k][j]
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ============================================================
    movq    24(%rbp), %r10     # r10 = F base
    movq    %r15, %rax
    shlq    $3, %rax           # rax = nl*8 (D column stride)

    xorq    %rdi, %rdi         # i = 0
.Lp2_i:
    cmpq    %r13, %rdi
    jge     .Lp2_done
    # rcx = &C[i][0]
    movq    32(%rbp), %rcx
    movq    %rdi, %r9
    imulq   %rbx, %r9
    shlq    $3, %r9
    leaq    (%rcx, %r9), %rcx
    # r9 = &F[i][0]
    movq    %rdi, %r9
    imulq   %r15, %r9
    shlq    $3, %r9
    addq    %r10, %r9
    xorq    %r8, %r8           # j = 0
.Lp2_j:
    cmpq    %r15, %r8
    jge     .Lp2_ine
    # rdx = &D[0][j]
    movq    40(%rbp), %rdx
    leaq    (%rdx, %r8, 8), %rdx
    xorpd   %xmm0, %xmm0
    xorq    %rsi, %rsi         # k = 0
.Lp2_k:
    cmpq    %rbx, %rsi
    jge     .Lp2_st
    movsd   (%rcx, %rsi, 8), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rdx
    incq    %rsi
    jmp     .Lp2_k
.Lp2_st:
    movsd   %xmm0, (%r9, %r8, 8)
    incq    %r8
    jmp     .Lp2_j
.Lp2_ine:
    incq    %rdi
    jmp     .Lp2_i
.Lp2_done:

    # ============================================================
    # Phase 3: G[i][j] = sum_k E[i][k] * F[k][j]
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ============================================================
    movq    %r15, %rax
    shlq    $3, %rax           # rax = nl*8 (F column stride)

    xorq    %rdi, %rdi         # i = 0
.Lp3_i:
    cmpq    %r12, %rdi
    jge     .Lp3_done
    # rcx = &E[i][0]
    movq    %rdi, %r9
    imulq   %r13, %r9
    shlq    $3, %r9
    leaq    (%r11, %r9), %rcx
    # rdx = &G[i][0]
    movq    48(%rbp), %r9
    movq    %rdi, %rdx
    imulq   %r15, %rdx
    shlq    $3, %rdx
    addq    %r9, %rdx
    xorq    %r8, %r8           # j = 0
.Lp3_j:
    cmpq    %r15, %r8
    jge     .Lp3_ine
    # rsi = &F[0][j]
    leaq    (%r10, %r8, 8), %rsi
    xorpd   %xmm0, %xmm0
    xorq    %r9, %r9           # k = 0
.Lp3_k:
    cmpq    %r13, %r9
    jge     .Lp3_st
    movsd   (%rcx, %r9, 8), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rsi
    incq    %r9
    jmp     .Lp3_k
.Lp3_st:
    movsd   %xmm0, (%rdx, %r8, 8)
    incq    %r8
    jmp     .Lp3_j
.Lp3_ine:
    incq    %rdi
    jmp     .Lp3_i
.Lp3_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
