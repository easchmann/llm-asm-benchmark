`asm
# =====================================================================
#  void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G);
#
#     G = (A * B) * (C * D)
#
#     A : ni x nk   B : nk x nj   C : nj x nm   D : nm x nl
#     E : ni x nj   F : nj x nl   G : ni x nl    row-major:
#     element (i,j) of a matrix with c columns is at index i*c + j.
#
#     E  <- A * B      (ni x nj)
#     F  <- C * D      (nj x nl)
#     G  <- E * F      (ni x nl)
#
#  Each of the three products is performed with the little kernel given
#  by the MATMUL macro below.  For one output row the kernel sweeps the
#  columns in groups of 4 (taking a whole 256 bit vector of PB per k),
#  accumulating over the whole k range in a ymm register, so every
#  output element is computed from scratch (no read-before-write of the
#  undefined E / F / G arrays).
#
#  GNU as, AT&T syntax, x86-64 / System V.  AVX (AVX2 is legal but only
#  plain AVX instructions are used).  No calls, no callee-saved
#  registers touched.
# =====================================================================

        .text

# ---------------------------------------------------------------------
#  macro MATMUL  Ri, Cj, Kk, PP, PQ, PR
#
#    PR[ Ri x Cj ] = PP[ Ri x Kk ] * PQ[ Kk x Cj ]      (row-major)
#
#    Ri, Cj, Kk, PP, PQ, PR are memory operands (longs / pointers).
#
#    Clobbers rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 and
#    ymm0/ymm1/ymm2 (xmm0/xmm1 as well).  Does not touch rsp,
#    the stack or any callee-saved register.
# ---------------------------------------------------------------------
.macro  MATMUL  Ri, Cj, Kk, PP, PQ, PR

        movq    \Ri, %r8                # rows still to do
        movq    \Cj, %r9                # columns of the output / of PQ
        shlq    $3, %r9                 # PQ row stride in bytes
        movq    \PP, %rdi               # PP[i][0]
        movq    \PR, %rcx               # PR[i][0]

0:                                      # ---------- one row ------------
        movq    \Cj, %r10               # columns left in this row
        movq    \PQ, %rsi               # PQ[0][j] for the current j

1:                                      # ---- 4 columns at a time ------
        cmpq    $4, %r10
        jb      3f                      # fewer than 4 columns -> tail

        movq    %rsi, %rdx              # runs over PQ[k][j] in k
        movq    %rdi, %rax              # runs over PP[i][k] in k
        movq    \Kk, %r11               # k counter (>= 1)
        vxorpd  %ymm0, %ymm0, %ymm0

2:                                      # ---------- k loop -------------
        vbroadcastsd (%rax), %ymm1      # ymm1 = PP[i][k]
        vmovupd  (%rdx), %ymm2          # ymm2 = PQ[k][j .. j+3]
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq     %r9, %rdx              # next row of PQ
        addq     $8, %rax               # next k of PP
        decq     %r11
        jnz      2b

        vmovupd  %ymm0, (%rcx)          # PR[i][j .. j+3]
        addq     $32, %rcx
        addq     $32, %rsi
        subq     $4, %r10
        jmp      1b

3:                                      # ---- tail: 0..3 columns -------
        testq    %r10, %r10
        jz       5f

4:                                      # ---- one scalar column --------
        movq    %rsi, %rdx              # PQ[k][j]
        movq    %rdi, %rax              # PP[i][k]
        movq    \Kk, %r11
        vxorpd  %xmm0, %xmm0, %xmm0

6:                                      # ---- k loop -------------------
        vmovsd   (%rax), %xmm1
        vmulsd   (%rdx), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        addq     %r9, %rdx
        addq     $8, %rax
        decq     %r11
        jnz      6b

        vmovsd   %xmm0, (%rcx)
        addq     $8, %rcx
        addq     $8, %rsi
        decq     %r10
        jnz      4b

5:                                      # ------- next row --------------
        movq    \Kk, %rax               # a row of PP holds Kk elements
        leaq    (%rdi,%rax,8), %rdi     # PP row pointer advance
        # rcx already points at the first element of the next PR row
        decq    %r8
        jnz     0b

.endm
# ---------------------------------------------------------------------


        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        # ---- keep every argument in our own frame -----------------
        subq    $128, %rsp

        movq    %rdi,    0(%rsp)        # ni
        movq    %rsi,    8(%rsp)        # nj
        movq    %rdx,   16(%rsp)        # nk
        movq    %rcx,   24(%rsp)        # nl
        movq    %r8,    32(%rsp)        # nm
        movq    %r9,    40(%rsp)        # E

        movq    136(%rsp), %rax         #  7: A
        movq    %rax,   48(%rsp)
        movq    144(%rsp), %rax         #  8: B
        movq    %rax,   56(%rsp)
        movq    152(%rsp), %rax         #  9: F
        movq    %rax,   64(%rsp)
        movq    160(%rsp), %rax         # 10: C
        movq    %rax,   72(%rsp)
        movq    168(%rsp), %rax         # 11: D
        movq    %rax,   80(%rsp)
        movq    176(%rsp), %rax         # 12: G
        movq    %rax,   88(%rsp)

        # ---------------- E = A * B  (ni x nk) * (nk x nj) ----------
        #   rows = ni, cols = nj, k = nk
        MATMUL  0(%rsp), 8(%rsp), 16(%rsp), 48(%rsp), 56(%rsp), 40(%rsp)

        # ---------------- F = C * D  (nj x nm) * (nm x nl) ----------
        #   rows = nj, cols = nl, k = nm
        MATMUL  8(%rsp), 24(%rsp), 32(%rsp), 72(%rsp), 80(%rsp), 64(%rsp)

        # ---------------- G = E * F  (ni x nj) * (nj x nl) ----------
        #   rows = ni, cols = nl, k = nj
        MATMUL  0(%rsp), 24(%rsp), 8(%rsp), 40(%rsp), 64(%rsp), 88(%rsp)

        vzeroupper
        addq    $128, %rsp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
`

/* call-id: 814158 */
