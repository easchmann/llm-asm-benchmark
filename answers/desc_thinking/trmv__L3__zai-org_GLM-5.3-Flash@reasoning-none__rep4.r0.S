# -----------------------------------------------------------------------------
# trmv.S
#
#   void trmv(long n, const double *L, const double *x, double *y);
#
# Computes y = L * x, where L is an n x n lower-triangular matrix stored
# row-major (element (i,j) at L[i*n + j]; only j <= i is meaningful, entries
# above the diagonal are ignored) and x, y hold n doubles each.  y is output
# only, its initial contents are ignored.
#
#     y[i] = sum_{j=0}^{i}  L[i*n + j] * x[j]
#
# Implementation: for every row i a dot product of L's row prefix (length
# i+1) with x's prefix is computed.  The inner loop is vectorized with AVX
# (256-bit vmulpd/vaddpd, no FMA), processing 8 doubles per iteration with
# two independent accumulators, followed by one 4-wide block and a scalar
# loop for the last (len & 3) elements.  Only elements j <= i of L are ever
# read and only elements 0..n-1 of x are ever read, so no out-of-bounds or
# upper-triangle accesses occur, including on the last row.
#
# x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
# Only caller-saved registers are used.  No calls, no AVX-512.
#
# Register map:
#   rdi = n (kept)      rsi = temp             r8 = row stride (8*n bytes)
#   rdx = x base (kept) rax = &L[i][j]         r9 = row index i
#   rcx = &y[i]         r11 = &x[j]            r10 = &L[i][0]
#   ymm0/ymm1 = vector accumulators, xmm2 = scalar tail accumulator
# -----------------------------------------------------------------------------
        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        movq    %rdi, %r8
        shlq    $3, %r8                 # r8 = 8*n = row stride in bytes
        xorl    %r9d, %r9d              # r9 = i = 0
        movq    %rsi, %r10              # r10 = &L[0][0]
        testq   %rdi, %rdi
        je      .Ldone

.Lrow_loop:                             # ---------------- row i ----------------
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator A
        vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator B
        movq    %r10, %rax              # rax = &L[i][0]
        movq    %rdx, %r11              # r11 = &x[0]

        # --- stage 1: floor(len / 8) groups of 8 doubles (len = i+1) ---
        leaq    1(%r9), %rsi            # rsi = len
        cmpq    $8, %rsi
        jb      .Lstage2
        shrq    $3, %rsi                # number of 8-element groups
        .p2align 4
.Lg8:
        vmovupd (%rax), %ymm2           # L[i][j .. j+3]
        vmovupd (%r11), %ymm3           # x[j .. j+3]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm2         # L[i][j+4 .. j+7]
        vmovupd 32(%r11), %ymm3         # x[j+4 .. j+7]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rax
        addq    $64, %r11
        decq    %rsi
        jne     .Lg8

        # --- stage 2: one final 4-wide block if 4 elements remain ---
.Lstage2:
        leaq    1(%r9), %rsi
        andq    $7, %rsi                # elements left after stage 1: len & 7
        shrq    $2, %rsi                # 1 if a 4-block is left, else 0
        je      .Lstage3
        vmovupd (%rax), %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %r11

        # --- stage 3: scalar loop for the last (len & 3) elements ---
.Lstage3:
        leaq    1(%r9), %rsi
        andq    $3, %rsi
        vxorpd  %xmm2, %xmm2, %xmm2     # tail accumulator = 0 (even if unused)
        je      .Lreduce
        .p2align 4
.Ltail:
        vmovsd  (%rax), %xmm3           # L[i][j]
        vmulsd  (%r11), %xmm3, %xmm3    # * x[j]
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rax
        addq    $8, %r11
        decq    %rsi
        jne     .Ltail

        # --- horizontal reduction: y[i] = sum of all accumulators ---
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0     # {a0+b0, a1+b1, a2+b2, a3+b3}
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = {c2, c3}
        vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = {c0+c2, c1+c3}
        vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = {c1+c3, c1+c3}
        vaddsd  %xmm1, %xmm0, %xmm0     # total sum in low lane
        vaddsd  %xmm2, %xmm0, %xmm0     # add scalar tail sum
        vmovsd  %xmm0, (%rcx)           # y[i] = result
        addq    $8, %rcx

        # --- advance to the next row ---
        addq    %r8, %r10
        incq    %r9
        cmpq    %rdi, %r9
        jb      .Lrow_loop

.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
