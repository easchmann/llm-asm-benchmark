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

    # Save pointer arguments to locals
    #   0(%rsp)  = A    (arg 7)
    #   8(%rsp)  = B    (arg 8)
    #  16(%rsp)  = E    (arg 6)
    #  24(%rsp)  = F    (arg 9)
    #  32(%rsp)  = C    (arg 10)
    #  40(%rsp)  = D    (arg 11)
    #  48(%rsp)  = G    (arg 12)
    movq    %r9,      16(%rsp)
    movq    16(%rbp), %rax
    movq    %rax, 0(%rsp)
    movq    24(%rbp), %rax
    movq    %rax, 8(%rsp)
    movq    32(%rbp), %rax
    movq    %rax, 24(%rsp)
    movq    40(%rbp), %rax
    movq    %rax, 32(%rsp)
    movq    48(%rbp), %rax
    movq    %rax, 40(%rsp)
    movq    56(%rbp), %rax
    movq    %rax, 48(%rsp)

    # ============================================================
    # Phase 1: E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ============================================================
    movq    0(%rsp),  %r10     # r10 = A
    movq    8(%rsp),  %r8      # r8 = B
    movq    16(%rsp), %r11     # r11 = E
    movq    %r13, %rax
    shlq    $3, %rax           # rax = nj * 8

    xorq    %rdi, %rdi         # i = 0
.Lp1_i:
    cmpq    %r12, %rdi
    jge     .Lp1_done
    # rsi = &A[i][0] = A + i*nk*8
    movq    %rdi, %rsi
    imulq   %r14, %rsi
    shlq    $3, %rsi
    addq    %r10, %rsi
    # rdx = &E[i][0] = E + i*nj*8
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    shlq    $3, %rdx
    addq    %r11, %rdx
    xorq    %rcx, %rcx         # j = 0
.Lp1_j:
    cmpq    %r13, %rcx
    jge     .Lp1_ine
    # r9 = &B[0][j] = B + j*8
    movq    %rcx, %r9
    shlq    $3, %r9
    addq    %r8, %r9
    xorpd   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.Lp1_k:
    cmpq    %r14, %r10
    jge     .Lp1_st
    movsd   (%rsi, %r10, 8), %xmm1   # A[i][k]
    movsd   (%r9), %xmm2              # B[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %r9                 # advance to B[k+1][j]
    incq    %r10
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
    movq    24(%rsp), %r10     # r10 = F
    movq    32(%rsp), %r8      # r8 = C
    movq    40(%rsp), %r9      # r9 = D
    movq    %r15, %rax
    shlq    $3, %rax           # rax = nl * 8

    xorq    %rdi, %rdi         # i = 0
.Lp2_i:
    cmpq    %r13, %rdi
    jge     .Lp2_done
    # rcx = &C[i][0] = C + i*nm*8
    movq    %rdi, %rcx
    imulq   %rbx, %rcx
    shlq    $3, %rcx
    addq    %r8, %rcx
    # r11 = &F[i][0] = F + i*nl*8
    movq    %rdi, %r11
    imulq   %r15, %r11
    shlq    $3, %r11
    addq    %r10, %r11
    xorq    %rdx, %rdx         # j = 0
.Lp2_j:
    cmpq    %r15, %rdx
    jge     .Lp2_ine
    # rsi = &D[0][j] = D + j*8
    movq    %rdx, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi
    xorpd   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.Lp2_k:
    cmpq    %rbx, %r10
    jge     .Lp2_st
    movsd   (%rcx, %r10, 8), %xmm1   # C[i][k]
    movsd   (%rsi), %xmm2             # D[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rsi                # advance to D[k+1][j]
    incq    %r10
    jmp     .Lp2_k
.Lp2_st:
    movsd   %xmm0, (%r11, %rdx, 8)   # F[i][j]
    incq    %rdx
    jmp     .Lp2_j
.Lp2_ine:
    incq    %rdi
    jmp     .Lp2_i
.Lp2_done:

    # ============================================================
    # Phase 3: G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ============================================================
    movq    16(%rsp), %r11     # r11 = E (reload from local)
    movq    24(%rsp), %r8      # r8 = F
    movq    48(%rsp), %r9      # r9 = G
    movq    %r15, %rax
    shlq    $3, %rax           # rax = nl * 8

    xorq    %rdi, %rdi         # i = 0
.Lp3_i:
    cmpq    %r12, %rdi
    jge     .Lp3_done
    # rcx = &E[i][0] = E + i*nj*8
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    shlq    $3, %rcx
    addq    %r11, %rcx
    # r10 = &G[i][0] = G + i*nl*8
    movq    %rdi, %r10
    imulq   %r15, %r10
    shlq    $3, %r10
    addq    %r9, %r10
    xorq    %rdx, %rdx         # j = 0
.Lp3_j:
    cmpq    %r15, %rdx
    jge     .Lp3_ine
    # rsi = &F[0][j] = F + j*8
    movq    %rdx, %rsi
    shlq    $3, %rsi
    addq    %r8, %rsi
    xorpd   %xmm0, %xmm0
    xorq    %r11, %r11         # k = 0
.Lp3_k:
    cmpq    %r13, %r11
    jge     .Lp3_st
    movsd   (%rcx, %r11, 8), %xmm1   # E[i][k]
    movsd   (%rsi), %xmm2             # F[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rsi                # advance to F[k+1][j]
    incq    %r11
    jmp     .Lp3_k
.Lp3_st:
    movsd   %xmm0, (%r10, %rdx, 8)   # G[i][j]
    incq    %rdx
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
