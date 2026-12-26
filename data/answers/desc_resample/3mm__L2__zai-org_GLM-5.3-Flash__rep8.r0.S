# mm3.S — G = (A*B)*(C*D)
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (no FMA, no AVX-512).
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Strategy:
#   E = A*B   (ni x nk) * (nk x nj)  -> rank-1 updates: for each i, zero E row,
#                                     then for each k add A(i,k) * B(k,:)
#   F = C*D   (nj x nm) * (nm x nl)  -> for each j, zero F row, then for each m
#                                     add C(j,m) * D(m,:)
#   G = E*F   (ni x nj) * (nj x nl)  -> for each i, zero G row, then for each j
#                                     add E(i,j) * F(j,:)
# All three products share the same "row times matrix" kernel, emitted as a macro.

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# Macro ROWGEMM:  Dst(N x q) = Left(N x P) * Right(P x q)   (row-major)
# Inputs (must be set up by caller):
#   %rdi = N (outer/product-row count)
#   %rsi = P (reduction length)
#   %rdx = q (columns of Right / Dst)
#   %rcx = Left  base pointer
#   %r8  = Right base pointer
#   %r9  = Dst   base pointer
# Clobbers: rax, rbx, rcx, rdx, rsi, rdi, r8-r15, ymm0/ymm1
# Preserves: %rdx (q) and %r9 (Right base) as loop invariants.
# ---------------------------------------------------------------------------
    .macro ROWGEMM
    movq    %rsi, %r12              # %r12 = P
    leaq    (,%rdx,8), %r15         # %r15 = q*8  (row stride of Right/Dst)
    movq    %rcx, %r13              # %r13 = current Left row pointer
    movq    %r9,  %r14              # %r14 = current Dst row pointer
    movq    %r8,  %r9               # %r9  = Right base pointer

    xorl    %ebx, %ebx              # i = 0
1:                                  # ---- outer loop over rows (i) ----
    # zero Dst row (q doubles starting at %r14)
    movq    %rdx, %rcx
    movq    %r14, %r11
2:
    movq    $0, (%r11)
    addq    $8, %r11
    decq    %rcx
    jnz     2b

    # inner loop over reduction index k (0 .. P-1)
    xorl    %r10d, %r10d            # k = 0
3:
    vbroadcastsd    (%r13,%r10,8), %ymm0    # ymm0 = s = Left[i,k] in all lanes
    movq    %r8,  %rcx              # src cursor  -> Right row k
    movq    %r14, %rax              # dst cursor  -> Dst row i
    movq    %rdx, %rsi              # count = q
4:                              # ---- vector loop, 4 doubles at a time ----
    cmpq    $4, %rsi
    jb      6f
    vmovupd (%rcx), %ymm1           # src
    vmulpd  %ymm0, %ymm1, %ymm1     # s * src
    vaddpd  (%rax), %ymm1, %ymm1    # + dst
    vmovupd %ymm1, (%rax)           # -> dst
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %rsi
    ja      4b
6:                              # ---- scalar remainder ----
    testq   %rsi, %rsi
    jz      7f
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rsi
    jnz     6b
7:
    addq    %r15, %r8               # advance to next Right row
    incq    %r10
    cmpq    %r12, %r10
    jb      3b

    # advance Left / Dst row pointers, next outer iteration
    leaq    (,%r12,8), %rax         # P*8
    addq    %rax, %r13
    addq    %r15, %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      1b
    .endm

# ---------------------------------------------------------------------------
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp               # stack locals

    # Stack locals:
    #   0(%rsp)   E pointer
    #   8(%rsp)   F pointer
    #  16(%rsp)   ni
    #  24(%rsp)   nj
    #  32(%rsp)   nl
    #  40(%rsp)   nm
    # Frame args: 16(%rbp)=A  24(%rbp)=B  32(%rbp)=F
    #             40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
    movq    %r9,  0(%rsp)           # save E
    movq    %rdi, 16(%rsp)          # save ni
    movq    %rsi, 24(%rsp)          # save nj
    movq    %rcx, 32(%rsp)          # save nl
    movq    %r8,  40(%rsp)          # save nm
    # %rdx = nk, %rsi = nj still hold their entry values here

    # ---------------- Phase 1: E = A*B ----------------
    # N=ni, P=nk, q=nj, Left=A, Right=B, Dst=E
    movq    %rdx, %rax              # nk
    movq    %rsi, %rdx              # q  = nj
    movq    %rax, %rsi              # P  = nk
    movq    16(%rbp), %rcx          # A
    movq    24(%rbp), %r8           # B
    movq    0(%rsp),  %r9           # E
    ROWGEMM

    # ---------------- Phase 2: F = C*D ----------------
    # N=nj, P=nm, q=nl, Left=C, Right=D, Dst=F
    movq    24(%rsp), %rdi          # N = nj
    movq    40(%rsp), %rsi          # P = nm
    movq    32(%rsp), %rdx          # q = nl
    movq    40(%rbp), %rcx          # C
    movq    48(%rbp), %r8           # D
    movq    32(%rbp), %rax          # F
    movq    %rax, 8(%rsp)           # save F
    movq    %rax, %r9
    ROWGEMM

    # ---------------- Phase 3: G = E*F ----------------
    # N=ni, P=nj, q=nl, Left=E, Right=F, Dst=G
    movq    16(%rsp), %rdi          # N = ni
    movq    24(%rsp), %rsi          # P = nj
    movq    32(%rsp), %rdx          # q = nl
    movq    0(%rsp),  %rcx          # E
    movq    8(%rsp),  %r8           # F
    movq    56(%rbp), %r9           # G
    ROWGEMM

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, . - mm3
