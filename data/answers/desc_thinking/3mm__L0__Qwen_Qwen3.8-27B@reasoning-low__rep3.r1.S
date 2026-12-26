.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    # Arguments (System V):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

    # Save callee-saved / needed values
    movq    %rbx, -8(%rbp)      # save rbx
    movq    %r8,  -16(%rbp)     # save nm
    movq    %r9,  -24(%rbp)     # save E pointer

    # Constants in callee-saved registers (never modified)
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl

    # ================================================================
    # Phase 1: E[i][j] = sum_k A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ================================================================
    movq    8(%rbp), %r9        # r9 = A base
    movq    16(%rbp), %r10      # r10 = B base
    movq    -24(%rbp), %r8      # r8 = E base (output)
    movq    %r13, %rax
    shlq    $3, %rax            # rax = nj*8 (B row stride)

    xorq    %r11, %r11          # i = 0
.Lp1_i:
    cmpq    %r12, %r11
    jge     .Lp1_done
    # rsi = A + i*nk*8
    movq    %r11, %rsi
    imulq   %r14, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi
    # rdi = E + i*nj*8
    movq    %r11, %rdi
    imulq   %r13, %rdi
    shlq    $3, %rdi
    addq    %r8, %rdi
    xorq    %rbx, %rbx          # j = 0
.Lp1_j:
    cmpq    %r13, %rbx
    jge     .Lp1_ine
    leaq    (%r10,%rbx,8), %rdx # rdx = &B[0][j]
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # k = 0
.Lp1_k:
    cmpq    %r14, %rcx
    jge     .Lp1_st
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rdx
    incq    %rcx
    jmp     .Lp1_k
.Lp1_st:
    movsd   %xmm0, (%rdi,%rbx,8)
    incq    %rbx
    jmp     .Lp1_j
.Lp1_ine:
    incq    %r11
    jmp     .Lp1_i
.Lp1_done:

    # ================================================================
    # Phase 2: F[i][j] = sum_k C[i][k] * D[k][j]
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ================================================================
    movq    32(%rbp), %r9       # r9 = C base
    movq    40(%rbp), %r10      # r10 = D base
    movq    24(%rbp), %r8       # r8 = F base (output)
    movq    %r15, %rax
    shlq    $3, %rax            # rax = nl*8 (D row stride)

    xorq    %r11, %r11          # i = 0
.Lp2_i:
    cmpq    %r13, %r11
    jge     .Lp2_done
    # rsi = C + i*nm*8
    movq    %r11, %rsi
    movq    -16(%rbp), %rcx     # nm (temp)
    imulq   %rcx, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi
    # rdi = F + i*nl*8
    movq    %r11, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi
    addq    %r8, %rdi
    # Load nm into r8 for use as k-bound in inner loop
    movq    -16(%rbp), %r8
    xorq    %rbx, %rbx          # j = 0
.Lp2_j:
    cmpq    %r15, %rbx
    jge     .Lp2_ine
    leaq    (%r10,%rbx,8), %rdx # rdx = &D[0][j]
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # k = 0
.Lp2_k:
    cmpq    %r8, %rcx
    jge     .Lp2_st
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rdx
    incq    %rcx
    jmp     .Lp2_k
.Lp2_st:
    movsd   %xmm0, (%rdi,%rbx,8)
    incq    %rbx
    jmp     .Lp2_j
.Lp2_ine:
    incq    %r11
    jmp     .Lp2_i
.Lp2_done:

    # ================================================================
    # Phase 3: G[i][j] = sum_k E[i][k] * F[k][j]
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ================================================================
    movq    -24(%rbp), %r9      # r9 = E base
    movq    24(%rbp), %r10      # r10 = F base
    movq    48(%rbp), %r8       # r8 = G base (output)
    movq    %r15, %rax
    shlq    $3, %rax            # rax = nl*8 (F row stride)

    xorq    %r11, %r11          # i = 0
.Lp3_i:
    cmpq    %r12, %r11
    jge     .Lp3_done
    # rsi = E + i*nj*8
    movq    %r11, %rsi
    imulq   %r13, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi
    # rdi = G + i*nl*8
    movq    %r11, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi
    addq    %r8, %rdi
    xorq    %rbx, %rbx          # j = 0
.Lp3_j:
    cmpq    %r15, %rbx
    jge     .Lp3_ine
    leaq    (%r10,%rbx,8), %rdx # rdx = &F[0][j]
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # k = 0
.Lp3_k:
    cmpq    %r13, %rcx
    jge     .Lp3_st
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    %rax, %rdx
    incq    %rcx
    jmp     .Lp3_k
.Lp3_st:
    movsd   %xmm0, (%rdi,%rbx,8)
    incq    %rbx
    jmp     .Lp3_j
.Lp3_ine:
    incq    %r11
    jmp     .Lp3_i
.Lp3_done:

    # Epilogue
    movq    -8(%rbp), %rbx
    leave
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
