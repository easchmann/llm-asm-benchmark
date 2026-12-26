# mm3: G = (A*B)(C*D)
#   pass 1: E = A * B      (ni x nk) * (nk x nj) -> E (ni x nj)
#   pass 2: F = C * D      (nj x nm) * (nm x nl) -> F (nj x nl)
#   pass 3: G = E * F      (ni x nj) * (nj x nl) -> G (ni x nl)
#
# Looking at the generic product Z (p x r) = X (p x q) * Y (q x r),
# a row of Z is accumulated as a sum of scaled rows of Y:
#     Z[row, *] = sum_t X[row,t] * Y[t, *]
# so the contiguous dimension (the columns) is vectorized.
#
# x86-64 System V, GNU assembler / AT&T syntax, SSE2+AVX+AVX2 only.

        .text
        .globl  mm3
        .type   mm3, @function

# -------------------------------------------------------------------------
# MMKERNEL - generic product kernel with these register roles:
#   %r12 = zrow : running pointer to Z[row,0]            (advanced by %r14)
#   %rbx = xrow : running pointer to X[row,0]            (advanced by %r15)
#   %r10 = Y    : base pointer of the right matrix Y     (constant)
#   %r13 = q    : inner bound (summation length)
#   %r14 = sY   = 8*r : row pitch of Y and Z  (bytes)
#   %r15 = sX   = 8*q : row pitch of X        (bytes)
#   %rdi = p    : number of rows (countdown)
#   %r11 = r    : number of output columns
# Clobbers: %rax,%rcx,%rdx,%rsi,%r8,%r9,%rbp and all vector registers.
# -------------------------------------------------------------------------
        .macro  MMKERNEL
        # column decomposition (constant for all rows) :
        #   %r8 = number of 32-column blocks, %r9 = number of 4-column groups
        movq    %r11, %r8
        shrq    $5, %r8
        movq    %r11, %r9
        andq    $31, %r9
        shrq    $2, %r9

        .p2align 4
.Lrow\@:
        xorl    %eax, %eax              # byte offset inside the output row

        # ---------------- 32-column blocks ----------------
        movq    %r8, %rsi
        testq   %rsi, %rsi
        jz      .Lg4\@

        .p2align 4
.Lblk\@:
        vbroadcastsd (%rbx), %ymm0      # coef = X[row,0]
        leaq    (%r10,%rax), %rbp       # yptr = Y + off (row 0 of Y)
        vmulpd  (%rbp), %ymm0, %ymm2
        vmulpd  32(%rbp), %ymm0, %ymm3
        vmulpd  64(%rbp), %ymm0, %ymm4
        vmulpd  96(%rbp), %ymm0, %ymm5
        vmulpd  128(%rbp), %ymm0, %ymm6
        vmulpd  160(%rbp), %ymm0, %ymm7
        vmulpd  192(%rbp), %ymm0, %ymm8
        vmulpd  224(%rbp), %ymm0, %ymm9

        movq    %r13, %rdx              # t = q-1
        decq    %rdx
        jz      .Lblkst\@                # q == 1 : nothing to accumulate
        leaq    8(%rbx), %rcx           # xptr = X[row,1]
.Lblkt\@:
        addq    %r14, %rbp              # yptr -> next row of Y
        vbroadcastsd (%rcx), %ymm0
        vaddpd  (%rbp), %ymm2, %ymm2
        vaddpd  32(%rbp), %ymm3, %ymm3
        vaddpd  64(%rbp), %ymm4, %ymm4
        vaddpd  96(%rbp), %ymm5, %ymm5
        vaddpd  128(%rbp), %ymm6, %ymm6
        vaddpd  160(%rbp), %ymm7, %ymm7
        vaddpd  192(%rbp), %ymm8, %ymm8
        vaddpd  224(%rbp), %ymm9, %ymm9
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lblkt\@
.Lblkst\@:
        vmovupd %ymm2, (%r12,%rax)
        vmovupd %ymm3, 32(%r12,%rax)
        vmovupd %ymm4, 64(%r12,%rax)
        vmovupd %ymm5, 96(%r12,%rax)
        vmovupd %ymm6, 128(%r12,%rax)
        vmovupd %ymm7, 160(%r12,%rax)
        vmovupd %ymm8, 192(%r12,%rax)
        vmovupd %ymm9, 224(%r12,%rax)
        addq    $256, %rax
        decq    %rsi
        jnz     .Lblk\@

        # ---------------- remaining 4-column groups ----------------
.Lg4\@:
        movq    %r9, %rsi
        testq   %rsi, %rsi
        jz      .Ltail2\@

        .p2align 4
.Lg4b\@:
        vbroadcastsd (%rbx), %ymm0
        leaq    (%r10,%rax), %rbp
        vmulpd  (%rbp), %ymm0, %ymm2

        movq    %r13, %rdx
        decq    %rdx
        jz      .Lg4st\@
        leaq    8(%rbx), %rcx
.Lg4t\@:
        addq    %r14, %rbp
        vbroadcastsd (%rcx), %ymm0
        vaddpd  (%rbp), %ymm2, %ymm2
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lg4t\@
.Lg4st\@:
        vmovupd %ymm2, (%r12,%rax)
        addq    $32, %rax
        decq    %rsi
        jnz     .Lg4b\@

        # ---------------- two-column tail (SSE2/AVX, 128 bit) ----------------
.Ltail2\@:
        testq   $2, %r11
        jz      .Ltail1\@

        vmovsd  (%rbx), %xmm0
        vunpcklpd %xmm0, %xmm0, %xmm0   # broadcast to both lanes
        leaq    (%r10,%rax), %rbp
        vmulpd  (%rbp), %xmm0, %xmm2

        movq    %r13, %rdx
        decq    %rdx
        jz      .Lt2st\@
        leaq    8(%rbx), %rcx
.Lt2\@:
        addq    %r14, %rbp
        vmovsd  (%rcx), %xmm0
        vunpcklpd %xmm0, %xmm0, %xmm0
        vaddpd  (%rbp), %xmm2, %xmm2
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lt2\@
.Lt2st\@:
        vmovupd %xmm2, (%r12,%rax)
        addq    $16, %rax

        # ---------------- one-column tail (scalar SSE2) ----------------
.Ltail1\@:
        testq   $1, %r11
        jz      .Lrowend\@

        vmovsd  (%rbx), %xmm0
        leaq    (%r10,%rax), %rbp
        vmulsd  (%rbp), %xmm0, %xmm1

        movq    %r13, %rdx
        decq    %rdx
        jz      .Lt1st\@
        leaq    8(%rbx), %rcx
.Lt1\@:
        addq    %r14, %rbp
        vmovsd  (%rcx), %xmm0
        vaddsd  (%rbp), %xmm1, %xmm1
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lt1\@
.Lt1st\@:
        vmovsd  %xmm1, (%r12,%rax)

        # ---------------- next row ----------------
.Lrowend\@:
        addq    %r14, %r12              # zrow += 8*r
        addq    %r15, %rbx              # xrow += 8*q
        decq    %rdi
        jnz     .Lrow\@
        .endm

# =========================================================================
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        # spill the register arguments into the local frame
        movq    %rdi, 0(%rsp)           # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8,  32(%rsp)          # nm
        movq    %r9,  40(%rsp)          # E
        # stacked arguments (relative to the current %rsp):
        #   A = 104(%rsp), B = 112(%rsp), F = 120(%rsp),
        #   C = 128(%rsp), D = 136(%rsp), G = 144(%rsp)

        # ================= pass 1 :  E = A * B =================
        #   Z = E (ni x nj), X = A (ni x nk), Y = B (nk x nj)
        #   p = ni, q = nk, r = nj
        movq    40(%rsp), %r12          # Z = E
        movq    104(%rsp), %rbx         # X = A
        movq    112(%rsp), %r10         # Y = B
        movq    0(%rsp), %rdi           # p = ni
        movq    16(%rsp), %r13          # q = nk
        movq    8(%rsp), %r11           # r = nj
        movq    %r11, %r14
        shlq    $3, %r14                # sY = 8*nj
        movq    %r13, %r15
        shlq    $3, %r15                # sX = 8*nk
        MMKERNEL

        # ================= pass 2 :  F = C * D =================
        #   Z = F (nj x nl), X = C (nj x nm), Y = D (nm x nl)
        #   p = nj, q = nm, r = nl
        movq    120(%rsp), %r12         # Z = F
        movq    128(%rsp), %rbx         # X = C
        movq    136(%rsp), %r10         # Y = D
        movq    8(%rsp), %rdi           # p = nj
        movq    32(%rsp), %r13          # q = nm
        movq    24(%rsp), %r11          # r = nl
        movq    %r11, %r14
        shlq    $3, %r14                # sY = 8*nl
        movq    %r13, %r15
        shlq    $3, %r15                # sX = 8*nm
        MMKERNEL

        # ================= pass 3 :  G = E * F =================
        #   Z = G (ni x nl), X = E (ni x nj), Y = F (nj x nl)
        #   p = ni, q = nj, r = nl
        movq    144(%rsp), %r12         # Z = G
        movq    40(%rsp), %rbx          # X = E
        movq    120(%rsp), %r10         # Y = F
        movq    0(%rsp), %rdi           # p = ni
        movq    8(%rsp), %r13           # q = nj
        movq    24(%rsp), %r11          # r = nl
        movq    %r11, %r14
        shlq    $3, %r14                # sY = 8*nl
        movq    %r13, %r15
        shlq    $3, %r15                # sX = 8*nj
        MMKERNEL

        # ================= epilogue =================
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
