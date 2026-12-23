# mm3 — triple matrix multiply for x86-64 Linux (System V), GNU as, AT&T syntax.
#
# E(ni x nj) = A(ni x nk) * B(nk x nj)
# F(nj x nl) = C(nj x nm) * D(nm x nl)
# G(ni x nl) = E(ni x nj) * F(nj x nl)
#
# Kernel strategy (row-major friendly), for R = P * Q:
#   for each row i of R:
#     zero R row
#     for k in 0..K-1:
#       pivot = P[i][k]
#       R[i][j] += pivot * Q[k][j]  for all j   (AVX 4-wide, scalar tail)

    .text
    .globl mm3

# ------------------------------------------------------------------
# MATMUL macro.  Register contract on entry:
#   %r8  = M (rows of P / rows of R)
#   %r9  = K (cols of P / rows of Q)
#   %r10 = N (cols of Q / cols of R)
#   %r11 = P (const double*, M x K)
#   %rbx = Q (const double*, K x N)
#   %r12 = R (double*,       M x N)
# Clobbers: rax, rcx, rdx, rdi, rsi, r9, r10, r13, r14, r15 and ymm/xmm regs.
# ------------------------------------------------------------------
.macro MATMUL
    xorl    %r13d, %r13d            # i = 0
.Li\@:
    # rcx = &R[i*N]   (row base, kept across k loop)
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%r12,%rax,8), %rcx
    # rdi = &P[i*K]   (walking pointer over k)
    movq    %r13, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rdi

    # ---- zero the R row -------------------------------------------
    movq    %r10, %r15              # vector count = N >> 2
    movq    %r10, %rdx
    shrq    $2, %r15
    andl    $3, %edx                # tail count = N & 3
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %rax
    testq   %r15, %r15
    jz      .Lz2\@
1:  vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $1, %r15
    jnz     1b
.Lz2\@:
    testq   %rdx, %rdx
    jz      .Lz3\@
2:  movq    $0, (%rax)
    addq    $8, %rax
    subq    $1, %rdx
    jnz     2b
.Lz3\@:

    # ---- k loop ----------------------------------------------------
    xorl    %r14d, %r14d
.Lk\@:
    vmovsd      (%rdi), %xmm3       # pivot (scalar)
    vbroadcastsd (%rdi), %ymm0      # pivot broadcast to all lanes (AVX m64 form)
    addq    $8, %rdi                # advance to P[i][k+1]

    # rsi = &Q[k*N]  (walking pointer over j)
    movq    %r14, %rax
    imulq   %r10, %rax
    leaq    (%rbx,%rax,8), %rsi

    movq    %r10, %r15
    movq    %r10, %rdx
    shrq    $2, %r15
    andl    $3, %edx
    movq    %rcx, %rax              # rax = &R[i*N] (walking pointer over j)

    # vector main loop: R[j] += pivot * Q[j], 4 doubles at a time
    testq   %r15, %r15
    jz      .Lv\@
1:  vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rax), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %rsi
    subq    $1, %r15
    jnz     1b
.Lv\@:
    # scalar tail: last (N & 3) elements
    testq   %rdx, %rdx
    jz      .Lkn\@
2:  vmovsd  (%rsi), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rax), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %rsi
    subq    $1, %rdx
    jnz     2b
.Lkn\@:
    addq    $1, %r14
    cmpq    %r9, %r14
    jne     .Lk\@

    addq    $1, %r13
    cmpq    %r8, %r13
    jne     .Li\@
.endm

# ------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV args:
#   rdi = ni   rsi = nj   rdx = nk   rcx = nl   r8 = nm   r9 = E
#   stack: 16(%rbp)=A  24(%rbp)=B  32(%rbp)=F  40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
# ------------------------------------------------------------------
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # spill sizes and the E pointer (E arrives in %r9, a caller-saved reg)
    movq    %r9,  40(%rsp)          # E
    movq    %rdi, 0(%rsp)           # ni
    movq    %rsi, 8(%rsp)           # nj
    movq    %rdx, 16(%rsp)          # nk
    movq    %rcx, 24(%rsp)          # nl
    movq    %r8,  32(%rsp)          # nm

    # ---- E = A * B :  M = ni, K = nk, N = nj ------------------------
    movq    0(%rsp),  %r8           # M = ni
    movq    16(%rsp), %r9           # K = nk
    movq    8(%rsp),  %r10          # N = nj
    movq    16(%rbp), %r11          # P = A
    movq    24(%rbp), %rbx          # Q = B
    movq    40(%rsp), %r12          # R = E
    MATMUL

    # ---- F = C * D :  M = nj, K = nm, N = nl ------------------------
    movq    8(%rsp),  %r8           # M = nj
    movq    32(%rsp), %r9           # K = nm
    movq    24(%rsp), %r10          # N = nl
    movq    40(%rbp), %r11          # P = C
    movq    48(%rbp), %rbx          # Q = D
    movq    32(%rbp), %r12          # R = F
    MATMUL

    # ---- G = E * F :  M = ni, K = nj, N = nl ------------------------
    movq    0(%rsp),  %r8           # M = ni
    movq    8(%rsp),  %r9           # K = nj
    movq    24(%rsp), %r10          # N = nl
    movq    40(%rsp), %r11          # P = E (computed above)
    movq    32(%rbp), %rbx          # Q = F (computed above)
    movq    56(%rbp), %r12          # R = G
    MATMUL

    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
