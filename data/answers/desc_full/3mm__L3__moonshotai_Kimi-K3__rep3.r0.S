# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   E = A * B   (ni x nj),   A: ni x nk, B: nk x nj
#   F = C * D   (nj x nl),   C: nj x nm, D: nm x nl
#   G = E * F   (ni x nl)
#
# Register arguments:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
# Stack arguments (after push %rbp):
#   16(%rbp)=A  24(%rbp)=B  32(%rbp)=F  40(%rbp)=C  48(%rbp)=D  56(%rbp)=G

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# MATMUL rows, K, cols, X, Y, M
#   M(r x cols) = X(r x K) * Y(K x cols), all row-major.
# Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm7.
# Uses 8(%rsp) as a scratch slot for the X end pointer.
# rows >= 1, K >= 1, cols >= 1.
# ---------------------------------------------------------------------------
    .macro MATMUL rows, K, cols, X, Y, M
    movq    \K, %r9                 # K
    movq    \cols, %r10             # cols
    movq    \X, %rdi                # X row pointer
    movq    \Y, %rsi                # Y base
    movq    \M, %rdx                # M row pointer
    movq    \rows, %r8
    imulq   %r9, %r8                # rows*K elements
    leaq    (%rdi,%r8,8), %r8
    movq    %r8, 8(%rsp)            # Xend = X + rows*K
.L_i\@:
    xorl    %r11d, %r11d            # j = 0
    movq    %r10, %r8
    shrq    $4, %r8                 # number of full 16-column blocks
    jz      .L_tailvec\@

    # ---- main loop: 16 columns at a time, accumulators in ymm4-ymm7 ----
.L_jb\@:
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xorl    %eax, %eax              # k = 0
    movq    %rsi, %rcx              # Yrow = Y
.L_k16\@:
    vbroadcastsd (%rdi,%rax,8), %ymm0       # X[i][k]
    vmovupd (%rcx,%r11,8), %ymm1            # Y[k][j+0..3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd 32(%rcx,%r11,8), %ymm1          # Y[k][j+4..7]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmovupd 64(%rcx,%r11,8), %ymm1          # Y[k][j+8..11]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm6
    vmovupd 96(%rcx,%r11,8), %ymm1          # Y[k][j+12..15]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7
    incq    %rax
    leaq    (%rcx,%r10,8), %rcx             # Yrow += cols
    cmpq    %r9, %rax
    jb      .L_k16\@
    vmovupd %ymm4, (%rdx,%r11,8)
    vmovupd %ymm5, 32(%rdx,%r11,8)
    vmovupd %ymm6, 64(%rdx,%r11,8)
    vmovupd %ymm7, 96(%rdx,%r11,8)
    addq    $16, %r11
    decq    %r8
    jnz     .L_jb\@

    # ---- tail: 4 columns at a time ----
.L_tailvec\@:
    leaq    4(%r11), %r8
    cmpq    %r10, %r8
    jg      .L_tailscalar\@
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax
    movq    %rsi, %rcx
.L_k4\@:
    vbroadcastsd (%rdi,%rax,8), %ymm0
    vmovupd (%rcx,%r11,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    incq    %rax
    leaq    (%rcx,%r10,8), %rcx
    cmpq    %r9, %rax
    jb      .L_k4\@
    vmovupd %ymm4, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .L_tailvec\@

    # ---- tail: single columns ----
.L_tailscalar\@:
    cmpq    %r10, %r11
    jge     .L_rowdone\@
    vxorpd  %xmm4, %xmm4, %xmm4
    xorl    %eax, %eax
    movq    %rsi, %rcx
.L_k1\@:
    vmovsd  (%rcx,%r11,8), %xmm1            # Y[k][j]
    vmulsd  (%rdi,%rax,8), %xmm1, %xmm1     # * X[i][k]
    vaddsd  %xmm1, %xmm4, %xmm4
    incq    %rax
    leaq    (%rcx,%r10,8), %rcx
    cmpq    %r9, %rax
    jb      .L_k1\@
    vmovsd  %xmm4, (%rdx,%r11,8)
    incq    %r11
    jmp     .L_tailscalar\@

.L_rowdone\@:
    leaq    (%rdi,%r9,8), %rdi              # next X row
    leaq    (%rdx,%r10,8), %rdx             # next M row
    cmpq    8(%rsp), %rdi
    jb      .L_i\@
    .endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    movq    %r9, (%rsp)             # save E
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r8, %rbx               # nm

    # E = A * B : rows=ni, K=nk, cols=nj
    MATMUL  %r12, %r14, %r13, 16(%rbp), 24(%rbp), (%rsp)

    # F = C * D : rows=nj, K=nm, cols=nl
    MATMUL  %r13, %rbx, %r15, 40(%rbp), 48(%rbp), 32(%rbp)

    # G = E * F : rows=ni, K=nj, cols=nl
    MATMUL  %r12, %r13, %r15, (%rsp), 32(%rbp), 56(%rbp)

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
