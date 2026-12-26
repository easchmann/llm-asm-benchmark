# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E (ni x nj)
#   %r10 = A (ni x nk)
#   %r11 = B (nk x nj)
#   [orig_rsp+0]  = F (nj x nl)
#   [orig_rsp+8]  = C (nj x nm)
#   [orig_rsp+16] = D (nm x nl)
#   [orig_rsp+24] = G (ni x nl)

    .text
    .globl mm3

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $160, %rsp

    # Save all arguments to local stack slots
    # [rsp+0]  = ni
    # [rsp+8]  = nj
    # [rsp+16] = nk
    # [rsp+24] = nl
    # [rsp+32] = nm
    # [rsp+40] = E
    # [rsp+48] = A
    # [rsp+56] = B
    # [rsp+64] = F
    # [rsp+72] = C
    # [rsp+80] = D
    # [rsp+88] = G

    movq    %rdi, (%rsp)        # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8,  32(%rsp)      # nm
    movq    %r9,  40(%rsp)      # E
    movq    %r10, 48(%rsp)      # A
    movq    %r11, 56(%rsp)      # B

    # Load F, C, D, G from original stack positions
    # After pushq %rbp and movq %rsp, %rbp, rbp points to saved rbp
    # Original stack args are at [rbp+8], [rbp+16], [rbp+24], [rbp+32]
    movq    8(%rbp),  64(%rsp)  # F
    movq    16(%rbp), 72(%rsp)  # C
    movq    24(%rbp), 80(%rsp)  # D
    movq    32(%rbp), 88(%rsp)  # G

    # ===========================
    # E = A * B
    # A is ni x nk, B is nk x nj, E is ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ===========================
    xorq    %rax, %rax          # i = 0
.L_e_i:
    movq    (%rsp), %rdi
    cmpq    %rdi, %rax
    jge     .L_e_done
    xorq    %rbx, %rbx          # j = 0
.L_e_j:
    movq    8(%rsp), %rsi
    cmpq    %rsi, %rbx
    jge     .L_e_ni
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # k = 0
.L_e_k:
    movq    16(%rsp), %rdx
    cmpq    %rdx, %rcx
    jge     .L_e_st
    # A[i][k]: ptr = A + (i*nk + k) * 8
    movq    48(%rsp), %r10      # A
    movq    16(%rsp), %r8       # nk
    imulq   %r8, %rax, %r8
    addq    %rcx, %r8
    leaq    (%r10, %r8, 8), %r10
    movsd   (%r10), %xmm1
    # B[k][j]: ptr = B + (k*nj + j) * 8
    movq    56(%rsp), %r11      # B
    movq    8(%rsp), %r9        # nj
    imulq   %r9, %rcx, %r9
    addq    %rbx, %r9
    leaq    (%r11, %r9, 8), %r11
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_e_k
.L_e_st:
    # Store E[i][j]
    movq    40(%rsp), %r9       # E
    movq    8(%rsp), %rsi       # nj
    imulq   %rsi, %rax, %r8
    addq    %rbx, %r8
    leaq    (%r9, %r8, 8), %r9
    movsd   %xmm0, (%r9)
    incq    %rbx
    jmp     .L_e_j
.L_e_ni:
    incq    %rax
    jmp     .L_e_i
.L_e_done:

    # ===========================
    # F = C * D
    # C is nj x nm, D is nm x nl, F is nj x nl
    # F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
    # ===========================
    xorq    %rax, %rax          # j = 0
.L_f_j:
    movq    8(%rsp), %rsi
    cmpq    %rsi, %rax
    jge     .L_f_done
    xorq    %rbx, %rbx          # l = 0
.L_f_l:
    movq    24(%rsp), %rsi
    cmpq    %rsi, %rbx
    jge     .L_f_nj
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # m = 0
.L_f_m:
    movq    32(%rsp), %rsi
    cmpq    %rsi, %rcx
    jge     .L_f_st
    # C[j][m]: ptr = C + (j*nm + m) * 8
    movq    72(%rsp), %r11      # C
    movq    32(%rsp), %r8       # nm
    imulq   %r8, %rax, %r8
    addq    %rcx, %r8
    leaq    (%r11, %r8, 8), %r11
    movsd   (%r11), %xmm1
    # D[m][l]: ptr = D + (m*nl + l) * 8
    movq    80(%rsp), %r10      # D
    movq    24(%rsp), %r9       # nl
    imulq   %r9, %rcx, %r9
    addq    %rbx, %r9
    leaq    (%r10, %r9, 8), %r10
    movsd   (%r10), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_f_m
.L_f_st:
    # Store F[j][l]
    movq    64(%rsp), %rdi      # F
    movq    24(%rsp), %rsi      # nl
    imulq   %rsi, %rax, %r8
    addq    %rbx, %r8
    leaq    (%rdi, %r8, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rbx
    jmp     .L_f_l
.L_f_nj:
    incq    %rax
    jmp     .L_f_j
.L_f_done:

    # ===========================
    # G = E * F
    # E is ni x nj, F is nj x nl, G is ni x nl
    # G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
    # ===========================
    xorq    %rax, %rax          # i = 0
.L_g_i:
    movq    (%rsp), %rsi
    cmpq    %rsi, %rax
    jge     .L_g_done
    xorq    %rbx, %rbx          # l = 0
.L_g_l:
    movq    24(%rsp), %rsi
    cmpq    %rsi, %rbx
    jge     .L_g_ni
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # j = 0
.L_g_j:
    movq    8(%rsp), %rsi
    cmpq    %rsi, %rcx
    jge     .L_g_st
    # E[i][j]: ptr = E + (i*nj + j) * 8
    movq    40(%rsp), %r10      # E
    movq    8(%rsp), %r8        # nj
    imulq   %r8, %rax, %r8
    addq    %rcx, %r8
    leaq    (%r10, %r8, 8), %r10
    movsd   (%r10), %xmm1
    # F[j][l]: ptr = F + (j*nl + l) * 8
    movq    64(%rsp), %r11      # F
    movq    24(%rsp), %r9       # nl
    imulq   %r9, %rcx, %r9
    addq    %rbx, %r9
    leaq    (%r11, %r9, 8), %r11
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_g_j
.L_g_st:
    # Store G[i][l]
    movq    88(%rsp), %rcx      # G
    movq    24(%rsp), %rsi      # nl
    imulq   %rsi, %rax, %r8
    addq    %rbx, %r8
    leaq    (%rcx, %r8, 8), %rcx
    movsd   %xmm0, (%rcx)
    incq    %rbx
    jmp     .L_g_l
.L_g_ni:
    incq    %rax
    jmp     .L_g_i
.L_g_done:

    # Restore stack and return
    addq    $160, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
