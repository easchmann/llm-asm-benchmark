#
# mm3  :  G = (A*B) * (C*D)
#
#   Stage 1 : E = A*B    (ni x nk) * (nk x nj) -> ni x nj
#   Stage 2 : F = C*D    (nj x nm) * (nm x nl) -> nj x nl
#   Stage 3 : G = E*F    (ni x nj) * (nj x nl) -> ni x nl
#
# All matrices are row-major doubles.  Each product is implemented as an
# axpy-style triple loop whose inner loop streams the contiguous (row)
# dimension, so the inner loop is a straight vector add/multiply chain:
#      for i: for k: Erow_i += A[i][k] * Brow_k   (vector over j)
#      for j: for m: Frow_j += C[j][m] * Drow_m   (vector over l)
#      for i: for j: Grow_i += E[i][j] * Frow_j   (vector over l)
#
# AVX2 = 4 doubles per instruction, tail = 2 doubles (XMM) + 1 double
# (scalar).  All loads/stores are unaligned (vmovupd / vmovsd), because
# rows are not guaranteed to be 32-byte aligned.  No FMA is used, only
# vmulpd + vaddpd.  No calls are made.
#
# System V arguments:
#   %rdi=ni  %rsi=nj  %rdx=nk  %rcx=nl  %r8=nm  %r9=E
#   8(%rsp)=A  16(%rsp)=B  24(%rsp)=F  32(%rsp)=C  40(%rsp)=D  48(%rsp)=G
#
# Frame layout after the entry pushes (rbp = entry_rsp-8):
#   16(%rbp)=A   24(%rbp)=B   32(%rbp)=F
#   40(%rbp)=C   48(%rbp)=D   56(%rbp)=G
#  -48(%rbp)=nm           <-- plan fix: ni,nj,nk,nl,nm,E must ALL stay
#                             live across every stage (6 values) while
#                             only 5 value registers are free besides
#                             %rbp, so nm is kept in one stack slot.
#
# Callee saved registers:
#   %rbp = frame pointer, %rbx = ni, %r12 = nj, %r13 = nk (stage 1) and
#   nm (stage 2), %r14 = nl, %r15 = E.  Everything else is scratch.
#

        .text
        .globl  mm3
        .type   mm3, @function

# =====================================================================
# CLEAR_ROW dst,len
#   Zero `len` doubles starting at (*dst).  dst/len are register names.
#   Clobbers: %rcx, %r9, %ymm0
# =====================================================================
.macro  CLEAR_ROW dst, len
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    \len, %rcx
        shrq    $2, %rcx
        xorq    %r9, %r9
        testq   %rcx, %rcx
        jz      .Lcrw\@
.Lcrl\@:
        vmovupd %ymm0, (\dst,%r9)
        addq    $32, %r9
        decq    %rcx
        jnz     .Lcrl\@
.Lcrw\@:
        testq   $2, \len
        jz      .Lcr1\@
        vmovupd %xmm0, (\dst,%r9)       # 2 leftover doubles
        addq    $16, %r9
.Lcr1\@:
        testq   $1, \len
        jz      .Lcrd\@
        vmovsd  %xmm0, (\dst,%r9)       # 1 leftover double
.Lcrd\@:
.endm

# =====================================================================
# MAC_ADD src,dst,len
#   *dst += coeff * (*src)   for `len` doubles.
#   src/dst are registers with the two row bases, len a register with the
#   number of doubles.  Coefficient is broadcast in %ymm0 (low lane of
#   %xmm0 too).  Clobbers: %rcx,%r8,%r9,%ymm0,%ymm1,%ymm2 / xmm variants
# =====================================================================
.macro  MAC_ADD src, dst, len
        movq    \src, %r8
        movq    \dst, %r9
        movq    \len, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Lmaw\@
.Lmal\@:
        vmovupd (%r8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r9), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%r9)
        addq    $32, %r8
        addq    $32, %r9
        decq    %rcx
        jnz     .Lmal\@
.Lmaw\@:
        testq   $2, \len
        jz      .Lma1\@
        vmovupd (%r8), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd (%r9), %xmm2
        vaddpd  %xmm2, %xmm1, %xmm2
        vmovupd %xmm2, (%r9)
        addq    $16, %r8
        addq    $16, %r9
.Lma1\@:
        testq   $1, \len
        jz      .Lmad\@
        vmovsd  (%r8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r9), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%r9)
.Lmad\@:
.endm

# =====================================================================
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %r8                     # nm -> -48(%rbp)

        movq    %rdi, %rbx              # ni
        movq    %rsi, %r12              # nj
        movq    %rdx, %r13              # nk
        movq    %rcx, %r14              # nl
        movq    %r9,  %r15              # E

# ---------------------------------------------------------------------
# Stage 1 : E = A * B
#   for i: clear E row i
#          for k: Erow_i += A[i][k] * Brow_k
#   Row stride of B and E is 8*nj.  A is walked sequentially (+8 / k),
#   which automatically advances 8*nk per i.
# ---------------------------------------------------------------------
        movq    %r12, %r11
        shlq    $3, %r11                # r11 = 8*nj
        movq    16(%rbp), %rsi          # running pointer into A
        movq    %r15, %rdi              # running pointer into E
        movq    %rbx, %rdx              # i counter

.L1i:
        CLEAR_ROW %rdi, %r12
        movq    24(%rbp), %rax          # row base of B
        movq    %r13, %r10              # k counter
.L1k:
        vbroadcastsd (%rsi), %ymm0      # a = A[i][k], broadcast
        addq    $8, %rsi
        MAC_ADD %rax, %rdi, %r12
        addq    %r11, %rax              # next row of B
        decq    %r10
        jnz     .L1k
        addq    %r11, %rdi              # next row of E
        decq    %rdx
        jnz     .L1i

# ---------------------------------------------------------------------
# Stage 2 : F = C * D
#   for j: clear F row j
#          for m: Frow_j += C[j][m] * Drow_m
#   Row stride of D and F is 8*nl.
# ---------------------------------------------------------------------
        movq    %r14, %r11
        shlq    $3, %r11                # r11 = 8*nl
        movq    40(%rbp), %rsi          # running pointer into C
        movq    32(%rbp), %rdi          # running pointer into F
        movq    %r12, %rdx              # j counter
        movq    -48(%rbp), %r13         # nm

.L2j:
        CLEAR_ROW %rdi, %r14
        movq    48(%rbp), %rax          # row base of D
        movq    %r13, %r10              # m counter
.L2m:
        vbroadcastsd (%rsi), %ymm0      # c = C[j][m], broadcast
        addq    $8, %rsi
        MAC_ADD %rax, %rdi, %r14
        addq    %r11, %rax              # next row of D
        decq    %r10
        jnz     .L2m
        addq    %r11, %rdi              # next row of F
        decq    %rdx
        jnz     .L2j

# ---------------------------------------------------------------------
# Stage 3 : G = E * F
#   for i: clear G row i
#          for j: Grow_i += E[i][j] * Frow_j
#   E is walked sequentially (+8 / j -> 8*nj per i).  G is written only
#   here, so its undefined initial contents do not matter.
# ---------------------------------------------------------------------
        movq    %r14, %r11
        shlq    $3, %r11                # r11 = 8*nl
        movq    %r15, %rsi              # running pointer into E
        movq    56(%rbp), %rdi          # running pointer into G
        movq    %rbx, %rdx              # i counter

.L3i:
        CLEAR_ROW %rdi, %r14
        movq    32(%rbp), %rax          # row base of F
        movq    %r12, %r10              # j counter
.L3j:
        vbroadcastsd (%rsi), %ymm0      # e = E[i][j], broadcast
        addq    $8, %rsi
        MAC_ADD %rax, %rdi, %r14
        addq    %r11, %rax              # next row of F
        decq    %r10
        jnz     .L3j
        addq    %r11, %rdi              # next row of G
        decq    %rdx
        jnz     .L3i

# ---------------------------------------------------------------------
# epilogue
# ---------------------------------------------------------------------
        popq    %r8                     # discard saved nm
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
