    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# Generic matmul phase: R = P * Q
#   On entry to the macro:
#       r8  = base of left matrix  P (m x K, row-major)
#       r9  = base of right matrix Q (K x n, row-major)
#       r10 = base of result       R (m x n, row-major)
#   Macro parameters:
#       \mreg = register holding m (result rows)
#       \nreg = register holding n (result columns)
#       \kreg = register holding K (inner dimension)
#   Uses:
#       rax = i, rcx = k, rdx = j
#       rsi = prow (P row i), rdi = qrow (Q row k), r11 = rrow (R row i)
#       r8  = n4 = n & -4   (vector column bound; P base already copied out)
#       ymm0 = broadcast P[i][k], ymm1/ymm2 = temps, ymm3 = all zeros
#   All bound registers are callee-saved and survive the whole phase.
# ---------------------------------------------------------------------------
    .macro  MM_PHASE mreg, nreg, kreg
    movq    %r8, %rsi               # prow = P
    movq    %r10, %r11              # rrow = R
    xorl    %eax, %eax              # i = 0
    movq    \nreg, %r8
    andq    $-4, %r8                # n4 = n & -4

.Lphase\@_iloop:
    cmpq    \mreg, %rax             # while (i < m)
    jge     .Lphase\@_idone

    # ---- zero result row R[i][0..n-1] ----
    xorl    %edx, %edx              # j = 0
.Lphase\@_zvloop:
    cmpq    %r8, %rdx               # while (j < n4) store 4 zeros
    jge     .Lphase\@_zvdone
    vmovupd %ymm3, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Lphase\@_zvloop
.Lphase\@_zvdone:
.Lphase\@_zsloop:
    cmpq    \nreg, %rdx             # scalar tail: while (j < n)
    jge     .Lphase\@_zsdone
    vmovsd  %xmm3, (%r11,%rdx,8)
    addq    $1, %rdx
    jmp     .Lphase\@_zsloop
.Lphase\@_zsdone:

    movq    %r9, %rdi               # qrow = Q
    xorl    %ecx, %ecx              # k = 0
.Lphase\@_kloop:
    cmpq    \kreg, %rcx             # while (k < K)
    jge     .Lphase\@_kdone

    vbroadcastsd (%rsi,%rcx,8), %ymm0   # ymm0 = P[i][k] in all lanes

    xorl    %edx, %edx              # j = 0
.Lphase\@_jvloop:
    cmpq    %r8, %rdx               # while (j < n4)
    jge     .Lphase\@_jvdone
    vmovupd (%rdi,%rdx,8), %ymm1    # Q[k][j..j+3]
    vmovupd (%r11,%rdx,8), %ymm2    # R[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Lphase\@_jvloop
.Lphase\@_jvdone:
.Lphase\@_jsloop:
    cmpq    \nreg, %rdx             # scalar tail: while (j < n)
    jge     .Lphase\@_jsdone
    vmovsd  (%rdi,%rdx,8), %xmm1    # Q[k][j]
    vmulsd  %xmm0, %xmm1, %xmm1     # * P[i][k] (low lane of broadcast)
    vaddsd  (%r11,%rdx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rdx,8)
    addq    $1, %rdx
    jmp     .Lphase\@_jsloop
.Lphase\@_jsdone:

    leaq    (%rdi,\nreg,8), %rdi    # qrow += 8*n
    addq    $1, %rcx                # k++
    jmp     .Lphase\@_kloop
.Lphase\@_kdone:

    leaq    (%rsi,\kreg,8), %rsi    # prow += 8*K
    leaq    (%r11,\nreg,8), %r11    # rrow += 8*n
    addq    $1, %rax                # i++
    jmp     .Lphase\@_iloop
.Lphase\@_idone:
    .endm

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Entry:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#         8(%rsp)=A 16(%rsp)=B 24(%rsp)=F 32(%rsp)=C 40(%rsp)=D 48(%rsp)=G
# After 6 pushes (48 bytes) the stack args shift to 56..96(%rsp).
# ---------------------------------------------------------------------------
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    %rcx, %r15              # r15 = nl
    movq    %r8,  %rbp              # rbp = nm
    movq    %r9,  %rbx              # rbx = E

    vxorpd  %ymm3, %ymm3, %ymm3     # all-zeros register

    # ---- Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj) ----
    movq    56(%rsp), %r8           # P = A
    movq    64(%rsp), %r9           # Q = B
    movq    %rbx, %r10              # R = E
    MM_PHASE %r12, %r13, %r14       # m=ni, n=nj, K=nk

    # ---- Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl) ----
    movq    80(%rsp), %r8           # P = C
    movq    88(%rsp), %r9           # Q = D
    movq    72(%rsp), %r10          # R = F
    MM_PHASE %r13, %r15, %rbp       # m=nj, n=nl, K=nm

    # ---- Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl) ----
    movq    %rbx, %r8               # P = E
    movq    72(%rsp), %r9           # Q = F
    movq    96(%rsp), %r10          # R = G
    MM_PHASE %r12, %r15, %r13       # m=ni, n=nl, K=nj

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
