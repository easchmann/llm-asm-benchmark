# ---------------------------------------------------------------------------
#  void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G);
#
#      E(ni x nj) = A(ni x nk) * B(nk x nj)
#      F(nj x nl) = C(nj x nm) * D(nm x nl)
#      G(ni x nl) = E(ni x nj) * F(nj x nl)
#
#  All matrices are stored row major: element (i,j) of a matrix with c
#  columns lives at i*c + j.   E and F are only scratch (their final
#  values are not required), G is written only.  Only SSE2/AVX/AVX2
#  instructions are used (no FMA, no AVX-512, no calls).
# ---------------------------------------------------------------------------

        .text

# ---------------------------------------------------------------------------
#  Generic kernel:   Z(p x r) = X(p x q) * Y(q x r)
#
#  Columns are processed by 8 (then 4, then 1) and, for a fixed set of
#  columns, all rows are done before the next column block is touched.
#  This way a panel of Y of q x 8 doubles is re-used by every row while
#  it still sits in the L1/L2 cache, and the accesses to X and Z are
#  perfectly sequential.  The inner loop is a dot product of one row of
#  X against a group of columns of Y, holding the accumulators in ymm.
#
#  Clobbers: rax, rcx, rdx, rsi, r8-r11, r12-r15, rbp, xmm/ymm
# ---------------------------------------------------------------------------

        .macro  mm_mul pn, qn, rn, px, py, pz

        mov     \qn, %r9                 # r9 = q (k dimension)
        lea     0(,%r9,8), %r13          # r13 = row stride of X  = q*8
        mov     \rn, %r10                # r10 = columns left
        lea     0(,%r10,8), %r14         # r14 = row stride of Y, Z = r*8
        mov     \px, %r12                # r12 = X base
        mov     \py, %r8                 # r8  = cursor in Y (column panel)
        mov     \pz, %rbp                # rbp = cursor in Z (column block)

# ---- 8 columns at a time -------------------------------------------------
.Lm\@_w8:
        cmp     $8, %r10
        jb      .Lm\@_w4
        mov     \pn, %r15                # rows left
        mov     %r12, %rax               # cursor in the current row of X
        mov     %rbp, %r11               # cursor in the current row of Z
.Lm\@_r8:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm4, %ymm4, %ymm4
        mov     %rax, %rdx               # X[i][k]
        mov     %r8,  %rsi               # Y[k][j..]
        mov     %r9,  %rcx               # k counter
.Lm\@_k8:
        vmovupd         (%rsi), %ymm1
        vmovupd         32(%rsi), %ymm3
        vbroadcastsd    (%rdx), %ymm2
        vmulpd          %ymm2, %ymm1, %ymm1
        vmulpd          %ymm2, %ymm3, %ymm3
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm4, %ymm4
        add     $8, %rdx
        add     %r14, %rsi
        dec     %rcx
        jnz     .Lm\@_k8
        vmovupd         %ymm0, (%r11)
        vmovupd         %ymm4, 32(%r11)
        add     %r13, %rax               # next row of X
        add     %r14, %r11               # next row of Z
        dec     %r15
        jnz     .Lm\@_r8
        add     $64, %r8                 # next column panel of Y
        add     $64, %rbp                # next column block of Z
        sub     $8, %r10
        jmp     .Lm\@_w8

# ---- 4 columns -----------------------------------------------------------
.Lm\@_w4:
        cmp     $4, %r10
        jb      .Lm\@_w1
        mov     \pn, %r15
        mov     %r12, %rax
        mov     %rbp, %r11
.Lm\@_r4:
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %rax, %rdx
        mov     %r8,  %rsi
        mov     %r9,  %rcx
.Lm\@_k4:
        vmovupd         (%rsi), %ymm1
        vbroadcastsd    (%rdx), %ymm2
        vmulpd          %ymm2, %ymm1, %ymm1
        vaddpd          %ymm1, %ymm0, %ymm0
        add     $8, %rdx
        add     %r14, %rsi
        dec     %rcx
        jnz     .Lm\@_k4
        vmovupd         %ymm0, (%r11)
        add     %r13, %rax
        add     %r14, %r11
        dec     %r15
        jnz     .Lm\@_r4
        add     $32, %r8
        add     $32, %rbp
        sub     $4, %r10

# ---- remaining 1..3 columns ----------------------------------------------
.Lm\@_w1:
        test    %r10, %r10
        jz      .Lm\@_done
.Lm\@_c1:
        mov     \pn, %r15
        mov     %r12, %rax
        mov     %rbp, %r11
.Lm\@_r1:
        vxorpd  %xmm0, %xmm0, %xmm0
        mov     %rax, %rdx
        mov     %r8,  %rsi
        mov     %r9,  %rcx
.Lm\@_k1:
        vmovsd          (%rsi), %xmm1
        vmulsd          (%rdx), %xmm1, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
        add     $8, %rdx
        add     %r14, %rsi
        dec     %rcx
        jnz     .Lm\@_k1
        vmovsd          %xmm0, (%r11)
        add     %r13, %rax
        add     %r14, %r11
        dec     %r15
        jnz     .Lm\@_r1
        add     $8, %r8
        add     $8, %rbp
        dec     %r10
        jnz     .Lm\@_c1

.Lm\@_done:
        .endm

# ---------------------------------------------------------------------------
#  Entry point
# ---------------------------------------------------------------------------
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        .byte   0xf3, 0x0f, 0x1e, 0xfa        # endbr64

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        # keep every argument in the local frame
        mov     %rdi, 0(%rsp)                # ni
        mov     %rsi, 8(%rsp)                # nj
        mov     %rdx, 16(%rsp)               # nk
        mov     %rcx, 24(%rsp)               # nl
        mov     %r8,  32(%rsp)               # nm
        mov     %r9,  40(%rsp)               # E
        mov     152(%rsp), %rax              # A  (stack argument 7)
        mov     %rax, 48(%rsp)
        mov     160(%rsp), %rax              # B  (stack argument 8)
        mov     %rax, 56(%rsp)
        mov     168(%rsp), %rax              # F  (stack argument 9)
        mov     %rax, 64(%rsp)
        mov     176(%rsp), %rax              # C  (stack argument 10)
        mov     %rax, 72(%rsp)
        mov     184(%rsp), %rax              # D  (stack argument 11)
        mov     %rax, 80(%rsp)
        mov     192(%rsp), %rax              # G  (stack argument 12)
        mov     %rax, 88(%rsp)

        # E (ni x nj) = A (ni x nk) * B (nk x nj)
        mm_mul  0(%rsp), 16(%rsp), 8(%rsp), 48(%rsp), 56(%rsp), 40(%rsp)

        # F (nj x nl) = C (nj x nm) * D (nm x nl)
        mm_mul  8(%rsp), 32(%rsp), 24(%rsp), 72(%rsp), 80(%rsp), 64(%rsp)

        # G (ni x nl) = E (ni x nj) * F (nj x nl)
        mm_mul  0(%rsp), 8(%rsp), 24(%rsp), 40(%rsp), 64(%rsp), 88(%rsp)

        vzeroupper

        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3

        .section        .note.GNU-stack,"",@progbits
