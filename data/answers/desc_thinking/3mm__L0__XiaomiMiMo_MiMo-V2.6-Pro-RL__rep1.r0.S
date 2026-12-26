#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G);
#
#   E = A * B   (ni x nk) * (nk x nj)
#   F = C * D   (nj x nm) * (nm x nl)
#   G = E * F   (ni x nj) * (nj x nl)      all row-major
#
# System V AMD64: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#                 8(%rsp)=A  16=B  24=F  32=C  40=D  48=G
#
# Strategy: for each row i of the output sweep the right matrix row by row,
# broadcasting Left(i,k) over a 4-wide AVX vector that streams the whole row
# of the right matrix and the output row (i-k-j order).  The k == 0 term is
# produced with a plain store (no zeroing pass needed), the remaining k terms
# are accumulated.
#

        .text

# ---------------------------------------------------------------------------
# MATMUL Out, Left, Right, Np, Nq, Nr
#   Out    : byte offset from %rsp of the p x r result
#   Left   : byte offset from %rsp of the p x q left operand
#   Right  : byte offset from %rsp of the q x r right operand
#   Np/Nq/Nr : registers with the three dimensions (never clobbered)
#
# Scratch registers used: rax, rcx, rdx, rsi, rdi, r8, r9, r10,
#                         ymm0/xmm0, ymm1/xmm1
# ---------------------------------------------------------------------------
        .macro  MATMUL Out, Left, Right, Np, Nq, Nr
        movq    \Out(%rsp),   %rsi          # base of result
        movq    \Left(%rsp),  %rdi          # left operand (walked sequentially)
        movq    \Right(%rsp), %r8           # right operand base
        movq    \Np,          %rax          # i counter
1:                                          # ---- outer i loop
        movq    %rsi, %r9                   # result row pointer
        movq    %r8,  %r10                  # right row pointer
        movq    \Nq,  %rcx                  # k counter

        # ---- k = 0 :  Out = a * Right
        vbroadcastsd (%rdi), %ymm0          # a = Left(i,0)
        addq    $8, %rdi
        movq    \Nr, %rdx
        cmpq    $4, %rdx
        jb      3f
2:
        vmulpd  (%r10),  %ymm0, %ymm1
        vmovupd %ymm1,   (%r9)
        addq    $32, %r10
        addq    $32, %r9
        subq    $4,  %rdx
        cmpq    $4,  %rdx
        jae     2b
3:
        testq   %rdx, %rdx
        jz      4f
5:
        vmulsd  (%r10), %xmm0, %xmm1
        vmovsd  %xmm1,  (%r9)
        addq    $8, %r10
        addq    $8, %r9
        decq    %rdx
        jnz     5b
4:
        decq    %rcx
        jz      8f                          # q == 1 -> row finished

        # ---- k = 1 .. Nq-1 :  Out += a * Right
6:
        vbroadcastsd (%rdi), %ymm0
        addq    $8, %rdi
        movq    %rsi, %r9
        movq    \Nr,  %rdx
        cmpq    $4,  %rdx
        jb      9f
7:
        vmulpd  (%r10), %ymm0, %ymm1
        vaddpd  (%r9),  %ymm1, %ymm1
        vmovupd %ymm1,  (%r9)
        addq    $32, %r10
        addq    $32, %r9
        subq    $4,  %rdx
        cmpq    $4,  %rdx
        jae     7b
9:
        testq   %rdx, %rdx
        jz      10f
11:
        vmulsd  (%r10), %xmm0, %xmm1
        vaddsd  (%r9),  %xmm1, %xmm1
        vmovsd  %xmm1,  (%r9)
        addq    $8, %r10
        addq    $8, %r9
        decq    %rdx
        jnz     11b
10:
        decq    %rcx
        jnz     6b
8:                                          # ---- next row of Out
        movq    %r9, %rsi                   # now points at the next row
        decq    %rax
        jnz     1b
        .endm

        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %r9                         # save E

        movq    %rdi, %r12                  # ni
        movq    %rsi, %r13                  # nj
        movq    %rdx, %r14                  # nk
        movq    %rcx, %r15                  # nl
        movq    %r8,  %rbx                  # nm

        # frame: 0=E  56=A  64=B  72=F  80=C  88=D  96=G

        MATMUL  0,  56, 64, %r12, %r14, %r13        # E = A * B
        MATMUL  72, 80, 88, %r13, %rbx, %r15        # F = C * D
        MATMUL  96, 0,  72, %r12, %r13, %r15        # G = E * F

        vzeroupper

        popq    %r9
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mm3, .-mm3
