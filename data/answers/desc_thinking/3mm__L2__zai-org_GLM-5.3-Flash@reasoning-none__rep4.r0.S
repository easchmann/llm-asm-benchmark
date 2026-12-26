# =============================================================================
#  mm3.S -- compute G = (A*B) * (C*D) for row-major double precision matrices.
#
#  void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G)
#
#    A : ni x nk     B : nk x nj     -> E : ni x nj  (scratch, A*B)
#    C : nj x nm     D : nm x nl     -> F : nj x nl  (scratch, C*D)
#    E : ni x nj     F : nj x nl     -> G : ni x nl  (result, E*F)
#
#  GNU assembler, AT&T syntax, System V ABI, x86-64 Linux.
#  Uses only AVX (VEX-encoded 128/256-bit ops); no AVX-512, no FMA.
# =============================================================================

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function

# -----------------------------------------------------------------------------
# mm3 entry.
# Register args:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack args (after prologue): 16(rbp)=A 24(rbp)=B 32(rbp)=F
#                              40(rbp)=C 48(rbp)=D 56(rbp)=G
# -----------------------------------------------------------------------------
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp                # keep rsp 16-byte aligned at the calls

        mov     %rdi, %rbx              # rbx = ni
        mov     %rsi, %r12              # r12 = nj
        mov     %rdx, %r14              # r14 = nk
        mov     %rcx, %r13              # r13 = nl
        mov     %r8,  %r15              # r15 = nm
        mov     %r9,  (%rsp)            # E pointer -> local stack slot

        # ---------------- E = A * B : kernel(ni, nk, nj, A, B, E)
        mov     %rbx, %rdi              # M = ni
        mov     %r14, %rsi              # K = nk
        mov     %r12, %rdx              # N = nj
        mov     16(%rbp), %rcx          # X = A
        mov     24(%rbp), %r8           # Y = B
                                        # Z = E (already in r9)
        call    .Lmulkernel

        # ---------------- F = C * D : kernel(nj, nm, nl, C, D, F)
        mov     %r12, %rdi              # M = nj
        mov     %r15, %rsi              # K = nm
        mov     %r13, %rdx              # N = nl
        mov     40(%rbp), %rcx          # X = C
        mov     48(%rbp), %r8           # Y = D
        mov     32(%rbp), %r9           # Z = F
        call    .Lmulkernel

        # ---------------- G = E * F : kernel(ni, nj, nl, E, F, G)
        mov     %rbx, %rdi              # M = ni
        mov     %r12, %rsi              # K = nj
        mov     %r13, %rdx              # N = nl
        mov     (%rsp), %rcx            # X = E
        mov     32(%rbp), %r8           # Y = F
        mov     56(%rbp), %r9           # Z = G
        call    .Lmulkernel

        vzeroupper
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

# -----------------------------------------------------------------------------
# Internal kernel:  Z(M x N) = X(M x K) * Y(K x N), all row-major.
#     rdi = M   rsi = K   rdx = N   rcx = X   r8 = Y   r9 = Z
#
# Strategy: for every row i of X, the columns of the Z row are produced in
# blocks, keeping the whole K-reduction inside ymm accumulators (no
# read-modify-write traffic on Z):
#   * groups of 16 columns  -> 4 independent 4-lane accumulators
#   * leftover 4-column chunks  -> 1 accumulator
#   * remaining 0..3 columns -> scalar loop
# Multiple independent accumulator chains hide the FP-add latency.
# Z may contain garbage on entry; it is only ever written, never read.
# -----------------------------------------------------------------------------
        .p2align 4
.Lmulkernel:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jz      .Lkrdone                # M == 0: nothing to do

        mov     %rsi, %r13              # r13 = K
        mov     %rdx, %r14
        and     $3, %r14                # r14 = N & 3      (scalar tail columns)
        mov     %rdx, %rsi
        shl     $3, %rsi                # rsi = 8*N        (Y/Z row stride)
        mov     %rdx, %rax
        shr     $2, %rax                # rax = N >> 2     (4-column chunks)
        mov     %rax, %rdx
        shr     $2, %rdx                # rdx = groups of 4 chunks (16 columns)
        mov     %rax, %rbp
        and     $3, %rbp                # rbp = leftover single chunks
        mov     %rcx, %r10              # r10 = current row of X
        mov     %r9,  %r11              # r11 = current row of Z

.Lkrow:                                 # ---- row i loop
        mov     %r8,  %r12              # r12 = Y column-block base (reset/row)
        mov     %rdx, %rax
        test    %rax, %rax
        jz      .Lkchunk

.Lkgrp:                                 # ---- 16-column groups
        mov     %r12, %r15              # r15 = Y block for this group
        mov     %r10, %rcx              # rcx walks xrow[k], k = 0..K-1
        vpxor   %xmm3, %xmm3, %xmm3     # four independent accumulators
        vpxor   %xmm4, %xmm4, %xmm4
        vpxor   %xmm5, %xmm5, %xmm5
        vpxor   %xmm6, %xmm6, %xmm6
        mov     %r13, %rbx              # rbx = K
        test    %rbx, %rbx
        jz      .Lkgrpst
.Lk16:
        vbroadcastsd (%rcx), %ymm0       # a = x[k]
        vmulpd  (%r15), %ymm0, %ymm1     # a * Y[k][ 0:3]
        vaddpd  %ymm1, %ymm3, %ymm3
        vmulpd  32(%r15), %ymm0, %ymm2   # a * Y[k][ 4:7]
        vaddpd  %ymm2, %ymm4, %ymm4
        vmulpd  64(%r15), %ymm0, %ymm1   # a * Y[k][ 8:11]
        vaddpd  %ymm1, %ymm5, %ymm5
        vmulpd  96(%r15), %ymm0, %ymm2   # a * Y[k][12:15]
        vaddpd  %ymm2, %ymm6, %ymm6
        add     %rsi, %r15               # next row of Y
        add     $8, %rcx                 # next k
        dec     %rbx
        jnz     .Lk16
.Lkgrpst:
        vmovupd %ymm3, (%r11)
        vmovupd %ymm4, 32(%r11)
        vmovupd %ymm5, 64(%r11)
        vmovupd %ymm6, 96(%r11)
        add     $128, %r12               # next group in Y
        add     $128, %r11               # next group in Z row
        dec     %rax
        jnz     .Lkgrp

.Lkchunk:                               # ---- leftover 4-column chunks (0..3)
        mov     %rbp, %rax
        test    %rax, %rax
        jz      .Lktail
.Lkchk:
        mov     %r12, %r15
        mov     %r10, %rcx
        vpxor   %xmm3, %xmm3, %xmm3
        mov     %r13, %rbx
        test    %rbx, %rbx
        jz      .Lkchkst
.Lk4:
        vbroadcastsd (%rcx), %ymm0       # a = x[k]
        vmulpd  (%r15), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        add     %rsi, %r15
        add     $8, %rcx
        dec     %rbx
        jnz     .Lk4
.Lkchkst:
        vmovupd %ymm3, (%r11)
        add     $32, %r12
        add     $32, %r11
        dec     %rax
        jnz     .Lkchk

.Lktail:                                # ---- remaining 0..3 scalar columns
        mov     %r14, %rax
        test    %rax, %rax
        jz      .Lkadv
.Lksc:
        mov     %r12, %r15               # Y column pointer
        mov     %r10, %rcx
        vpxor   %xmm3, %xmm3, %xmm3
        mov     %r13, %rbx
        test    %rbx, %rbx
        jz      .Lkscst
.Lk1:
        vmovsd  (%r15), %xmm1            # Y[k][j]
        vmulsd  (%rcx), %xmm1, %xmm1     # x[k] * Y[k][j]
        vaddsd  %xmm1, %xmm3, %xmm3
        add     %rsi, %r15
        add     $8, %rcx
        dec     %rbx
        jnz     .Lk1
.Lkscst:
        vmovsd  %xmm3, (%r11)
        add     $8, %r12
        add     $8, %r11
        dec     %rax
        jnz     .Lksc

.Lkadv:                                 # ---- advance to next row
        lea     (%r10,%r13,8), %r10      # xrow += 8*K
        dec     %rdi                     # zrow already advanced by 8*N
        jnz     .Lkrow

.Lkrdone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm3, .-mm3
