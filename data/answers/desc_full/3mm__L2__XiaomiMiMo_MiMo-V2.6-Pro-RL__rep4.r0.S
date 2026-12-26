# =====================================================================
#  void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G);
#
#  Computes   G = (A * B) * (C * D)
#
#    A : ni x nk   B : nk x nj   C : nj x nm   D : nm x nl
#    E : ni x nj   F : nj x nl   G : ni x nl
#
#  All matrices are row-major: element (i,j) of a matrix with c
#  columns lives at index i*c + j.  E and F are used as scratch and
#  hold the two partial products A*B and C*D.
#
#  Implementation: three matrix products are performed with a single
#  kernel (macro GEMM below).  The kernel computes
#       PO(R x C) = PA(R x K) * PB(K x C)
#  by sweeping the output in blocks of columns and summing over the
#  whole k range in AVX registers (4 ymm accumulators = 32 columns per
#  block), so the destination is written exactly once per element and
#  the uninitialised input matrices never have to be zeroed first.
#
#  GNU as, AT&T syntax, x86-64 / SysV, AVX (+AVX2) only.
# =====================================================================

    .text

# ---------------------------------------------------------------------
#  macro GEMM  R, C, K, PA, PB, PO
#
#   R , C , K   : memory locations holding the three dimensions (long)
#   PA, PB, PO  : memory locations holding the three pointers
#
#   PO[R x C] = PA[R x K] * PB[K x C]     (row-major)
#
#   The arguments are memory references because the macro re-reads
#   them inside its loops.  The macro clobbers %rax %rcx %rdx %rsi
#   %rdi %r8 %r9 %r10 %r11 and vectors %ymm0..%ymm8, %xmm0, %xmm1.
#   It never touches the stack, %rsp or any callee-saved register.
# ---------------------------------------------------------------------
.macro  GEMM  R, C, K, PA, PB, PO

        movq    \R, %r8                 # rows still to do
        movq    \C, %r9                 # number of columns
        shlq    $3, %r9                 # row stride in bytes
        movq    \PA, %rdi               # pointer to PA row i
        movq    \PO, %rcx               # pointer to PO row i

1:                                      # ---------- row ----------------
        movq    \C, %r10                # columns left in this row
        movq    \PB, %rsi               # pointer into PB row 0

2:                                      # ------- column block ----------
        cmpq    $32, %r10
        jb      4f

        # ---------- 32 columns: 4 ymm accumulators ------------------
        movq    %rsi, %rdx              # PB pointer for the k loop
        movq    %rdi, %rax              # PA pointer for the k loop
        movq    \K, %r11                # k counter (>= 1)
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

3:                                      # ---------- k loop -------------
        vbroadcastsd (%rax), %ymm4      # a = PA[i][k]
        vmovupd  0(%rdx), %ymm5         # PB[k][j+0 .. j+7 ]
        vmovupd 32(%rdx), %ymm6
        vmovupd 64(%rdx), %ymm7
        vmovupd 96(%rdx), %ymm8
        vmulpd   %ymm4, %ymm5, %ymm5
        vmulpd   %ymm4, %ymm6, %ymm6
        vmulpd   %ymm4, %ymm7, %ymm7
        vmulpd   %ymm4, %ymm8, %ymm8
        vaddpd   %ymm5, %ymm0, %ymm0
        vaddpd   %ymm6, %ymm1, %ymm1
        vaddpd   %ymm7, %ymm2, %ymm2
        vaddpd   %ymm8, %ymm3, %ymm3
        addq     %r9, %rdx              # next row of PB
        addq     $8, %rax               # next element of PA
        decq     %r11
        jnz      3b

        vmovupd  %ymm0,  0(%rcx)        # store the 32 results
        vmovupd  %ymm1, 32(%rcx)
        vmovupd  %ymm2, 64(%rcx)
        vmovupd  %ymm3, 96(%rcx)
        addq     $256, %rcx
        addq     $256, %rsi
        subq     $32, %r10
        jmp      2b

4:                                      # ------- 8 columns -------------
        cmpq     $8, %r10
        jb       6f
        movq     %rsi, %rdx
        movq     %rdi, %rax
        movq     \K, %r11
        vxorpd   %ymm0, %ymm0, %ymm0

5:
        vbroadcastsd (%rax), %ymm4
        vmovupd  (%rdx), %ymm5
        vmulpd   %ymm4, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm0, %ymm0
        addq     %r9, %rdx
        addq     $8, %rax
        decq     %r11
        jnz      5b
        vmovupd  %ymm0, (%rcx)          # store the 8 results
        addq     $64, %rcx
        addq     $64, %rsi
        subq     $8, %r10
        jmp      2b

6:                                      # -- remaining 0..7 columns ----
        testq    %r10, %r10
        jz       9f

7:                                      # --- one scalar column ---------
        vxorpd   %xmm0, %xmm0, %xmm0    # accumulates PO[i][j]
        movq     %rdi, %rax             # PA row
        movq     %rsi, %rdx             # PB column
        movq     \K, %r11
8:
        vmovsd   (%rax), %xmm1
        vmulsd   (%rdx), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        addq     %r9, %rdx
        addq     $8, %rax
        decq     %r11
        jnz      8b
        vmovsd   %xmm0, (%rcx)          # store the result
        addq     $8, %rcx
        addq     $8, %rsi
        decq     %r10
        jnz      7b

9:                                      # ------- next row --------------
        movq     \K, %rax               # a row of PA holds K elements
        leaq     (%rdi,%rax,8), %rdi    # PA row pointer advance
        # rcx already points to the first element of the next PO row
        decq     %r8
        jnz      1b

.endm
# ---------------------------------------------------------------------


    .globl  mm3
    .type   mm3, @function
    .p2align 4
mm3:
    # ---- local frame: copy every argument below the incoming ones ----
    subq    $128, %rsp

    movq    %rdi,    0(%rsp)           # ni
    movq    %rsi,    8(%rsp)           # nj
    movq    %rdx,   16(%rsp)           # nk
    movq    %rcx,   24(%rsp)           # nl
    movq    %r8,    32(%rsp)           # nm
    movq    %r9,    40(%rsp)           # E

    movq    136(%rsp), %rax            #  7th argument: A
    movq    %rax,   48(%rsp)
    movq    144(%rsp), %rax            #  8th argument: B
    movq    %rax,   56(%rsp)
    movq    152(%rsp), %rax            #  9th argument: F
    movq    %rax,   64(%rsp)
    movq    160(%rsp), %rax            # 10th argument: C
    movq    %rax,   72(%rsp)
    movq    168(%rsp), %rax            # 11th argument: D
    movq    %rax,   80(%rsp)
    movq    176(%rsp), %rax            # 12th argument: G
    movq    %rax,   88(%rsp)

    # ---------------- 1) E = A * B ------------------------------------
    #   R = ni, C = nj, K = nk, PA = A, PB = B, PO = E
    GEMM    0(%rsp), 8(%rsp), 16(%rsp), 48(%rsp), 56(%rsp), 40(%rsp)

    # ---------------- 2) F = C * D ------------------------------------
    #   R = nj, C = nl, K = nm, PA = C, PB = D, PO = F
    GEMM    8(%rsp), 24(%rsp), 32(%rsp), 72(%rsp), 80(%rsp), 64(%rsp)

    # ---------------- 3) G = E * F ------------------------------------
    #   R = ni, C = nl, K = nj, PA = E, PB = F, PO = G
    GEMM    0(%rsp), 24(%rsp), 8(%rsp), 40(%rsp), 64(%rsp), 88(%rsp)

    vzeroupper
    addq    $128, %rsp
    ret

    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
