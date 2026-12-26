# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B)*(C*D):
#   step 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
#   step 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
#   step 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# All matrices row-major.  Each product is computed row-by-row: for one
# output row, the row is zeroed, then for every t the scalar
# src_row[t] is broadcast and multiplied against row t of the right
# factor, accumulating into the output row.  This keeps the inner loop
# (over the row length) fully vectorizable.
#
# GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX/AVX2 only.

    .text
    .globl mm3
    .type mm3, @function

# ---------------------------------------------------------------------------
# MULSTEP src, cnt, mbase, outrow, n
#
# outrow[0..n-1] (doubles) = sum over t of  src[t] * mbase[t/n + j]
#   (i.e. src is the current row of the left factor, mbase the base of
#    the right factor whose row stride equals n).
#
#   src    : pointer to current row of left factor; advanced by 8 bytes
#            per iteration (ends one row further).
#   cnt    : number of contraction terms (nk/nm/nj); destroyed (becomes 0).
#   mbase  : base of right factor; advanced past the whole matrix
#            (cnt * n * 8 bytes).
#   outrow : pointer to current output row; preserved.
#   n      : row length (nj/nl); preserved.
#
# Clobbers: %rax, %r10, %r11, %ymm0-%ymm5.
# ---------------------------------------------------------------------------
.macro MULSTEP src, cnt, mbase, outrow, n
    # ---- zero the output row (n doubles) ----
    movq    \n, %r10
    movq    \outrow, %r11
    vxorps  %xmm0, %xmm0, %xmm0
.Lzv\@:
    cmpq    $4, %r10
    jb      .Lzt\@
    vmovupd %ymm0, (%r11)
    addq    $32, %r11
    subq    $4, %r10
    jmp     .Lzv\@
.Lzt\@:
    testq   %r10, %r10
    jz      .Lzd\@
    vmovsd  %xmm0, (%r11)
    addq    $8, %r11
    decq    %r10
    jmp     .Lzt\@
.Lzd\@:
    # ---- main contraction loop over t ----
.Lk\@:
    vbroadcastsd (\src), %ymm1        # a = src[t]
    movq    \n, %r10                  # j = remaining columns
    movq    \outrow, %r11             # output row pointer
    movq    \mbase, %rax              # current row of right factor
.Ljv\@:
    cmpq    $8, %r10
    jb      .Ljt\@
    vmovupd (%r11), %ymm2
    vmovupd 32(%r11), %ymm4
    vmovupd (%rax), %ymm3
    vmovupd 32(%rax), %ymm5
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm2, (%r11)
    vmovupd %ymm4, 32(%r11)
    addq    $64, %r11
    addq    $64, %rax
    subq    $8, %r10
    jmp     .Ljv\@
.Ljt\@:
    testq   %r10, %r10
    jz      .Ljd\@
    vmovsd  (%r11), %xmm2
    vmovsd  (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
    addq    $8, %r11
    addq    $8, %rax
    decq    %r10
    jmp     .Ljt\@
.Ljd\@:
    addq    $8, \src                  # next element of left-factor row
    leaq    (\mbase,\n,8), \mbase     # next row of right factor
    decq    \cnt
    jnz     .Lk\@
.endm

# ---------------------------------------------------------------------------
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r9                       # save E pointer
    # stack after 7 pushes (56 bytes):
    #   A at 64(%rsp), B at 72, F at 80, C at 88, D at 96, G at 104, E at 0
    movq    %rdi, %rbx                # rbx = ni
    movq    %rsi, %rbp                # rbp = nj
    movq    %rdx, %r12                # r12 = nk
    movq    %rcx, %r13                # r13 = nl
    movq    %r8,  %r14                # r14 = nm
    # r9 = E (right where we need it)

    # ---------------- step 1: E = A * B ----------------
    movq    64(%rsp), %rdi            # rdi = A
    movq    72(%rsp), %rsi            # rsi = B
    movq    %rbx, %r15                # row countdown = ni
.L1i:
    movq    %r12, %rcx                # contraction count = nk
    MULSTEP %rdi, %rcx, %rsi, %r9, %rbp
    leaq    (%rdi,%r12,8), %rdi       # next row of A
    leaq    (%r9,%rbp,8), %r9         # next row of E
    movq    72(%rsp), %rsi            # reset mbase to B
    decq    %r15
    jnz     .L1i

    # ---------------- step 2: F = C * D ----------------
    movq    88(%rsp), %rdi            # rdi = C
    movq    96(%rsp), %rsi            # rsi = D
    movq    80(%rsp), %r9             # r9  = F
    movq    %rbp, %r15                # row countdown = nj
.L2i:
    movq    %r14, %rcx                # contraction count = nm
    MULSTEP %rdi, %rcx, %rsi, %r9, %r13
    leaq    (%rdi,%r14,8), %rdi       # next row of C
    leaq    (%r9,%r13,8), %r9         # next row of F
    movq    96(%rsp), %rsi            # reset mbase to D
    decq    %r15
    jnz     .L2i

    # ---------------- step 3: G = E * F ----------------
    movq    (%rsp), %r9               # r9  = E (saved base)
    movq    104(%rsp), %r8            # r8  = G
    movq    %rbx, %r15                # row countdown = ni
.L3i:
    movq    %rbp, %rcx                # contraction count = nj
    MULSTEP %r9, %rcx, %rsi, %r8, %r13
    leaq    (%r9,%rbp,8), %r9         # next row of E
    leaq    (%r8,%r13,8), %r8         # next row of G
    movq    80(%rsp), %rsi            # reset mbase to F
    decq    %r15
    jnz     .L3i

    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
