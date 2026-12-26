# ---------------------------------------------------------------------------
# void fwd_bwd_apply(const double *w, double *g, const double *M,
#                    long cols, double *h, const double *z, long rows);
#
#   g = M   * w    (length rows)
#   h = M^T * z    (length cols)
#
#   M is rows x cols, column-major:  M(i,j) == M[j*rows + i]
#
#   The matrix is traversed exactly once, column by column:
#
#       g[i] = 0;                              <- g is output only, the
#                                                 incoming content is garbage
#       for (j = 0; j < cols; ++j) {
#           double wj = w[j], d = 0;
#           for (i = 0; i < rows; ++i) {
#               double mij = M[j*rows + i];
#               d    += z[i] * mij;            /* -> h  */
#               g[i] += wj  * mij;             /* -> g  */
#           }
#           h[j] = d;
#       }
#
# System V AMD64:
#       rdi = w , rsi = g , rdx = M , rcx = cols , r8 = h , r9 = z
#       8(%rsp) = rows   (7th argument)
#
# Only caller-saved GPRs / xmm / ymm registers are used.  No calls are made,
# no stack frame is built.  All memory accesses use *_upd / scalar moves, so
# no alignment is assumed for any array.  Instruction sets: SSE2 + AVX.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  fwd_bwd_apply
        .type   fwd_bwd_apply, @function
fwd_bwd_apply:
        movq    8(%rsp), %r10           # r10 = rows   (7th argument)
        testq   %rcx, %rcx              # cols > 0 ?
        jle     .Ldone
        testq   %r10, %r10              # rows > 0 ?
        jle     .Ldone

        shlq    $3, %r10                # r10 = rows*8 = bytes per column

        # ------------------------------------------------------------------
        #  g[] = 0    (g is output only, its incoming contents are garbage,
        #              so we must NOT accumulate into them)
        # ------------------------------------------------------------------
        vxorpd  %ymm1, %ymm1, %ymm1     # zero register
        xorq    %rax, %rax
        movq    %r10, %r11
        andq    $-64, %r11              # r11 = rows*8 rounded down to 64
        testq   %r11, %r11
        je      .Lztail
        .p2align 4
.Lz8:
        vmovupd %ymm1, (%rsi,%rax)      # 4 doubles
        vmovupd %ymm1, 32(%rsi,%rax)    # 4 more -> 8 rows zeroed
        addq    $64, %rax
        cmpq    %r11, %rax
        jb      .Lz8
.Lztail:
        cmpq    %r10, %rax
        jae     .Lzdone
.Lz1:
        vmovsd  %xmm1, (%rsi,%rax)      # one double at a time
        addq    $8, %rax
        cmpq    %r10, %rax
        jb      .Lz1
.Lzdone:
        # r11 keeps the rdrowsed-down-to-64 bound for the row loops below

        # ------------------------------------------------------------------
        #  loop over the columns of M
        # ------------------------------------------------------------------
.Lcol:
        vbroadcastsd (%rdi), %ymm0      # ymm0 = w[j] in all four lanes
        vxorpd  %ymm8, %ymm8, %ymm8     # dot accumulators (rows i..i+3)
        vxorpd  %ymm9, %ymm9, %ymm9     # dot accumulators (rows i+4..i+7)
        vxorpd  %ymm7, %ymm7, %ymm7     # scalar dot accumulator for the tail
        xorq    %rax, %rax              # byte offset of row i

        # ---------------- rows: 8 per iteration --------------------------
        jmp     .L8chk
        .p2align 4
.L8:
        vmovupd (%rdx,%rax), %ymm1      # M[i..i+3,   j]
        vmovupd 32(%rdx,%rax), %ymm2    # M[i+4..i+7, j]
        vmovupd (%r9,%rax), %ymm3       # z[i..i+3]
        vmovupd 32(%r9,%rax), %ymm4     # z[i+4..i+7]

        vmulpd  %ymm3, %ymm1, %ymm5     # z * M   (low half)
        vmulpd  %ymm4, %ymm2, %ymm6     # z * M   (high half)
        vaddpd  %ymm5, %ymm8, %ymm8     # accumulate the dot product
        vaddpd  %ymm6, %ymm9, %ymm9

        vmulpd  %ymm0, %ymm1, %ymm5     # w[j] * M (low half)
        vmulpd  %ymm0, %ymm2, %ymm6     # w[j] * M (high half)
        vmovupd (%rsi,%rax), %ymm3      # g[i..i+3]   (already zeroed)
        vmovupd 32(%rsi,%rax), %ymm4    # g[i+4..i+7] (already zeroed)
        vaddpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm3, (%rsi,%rax)
        vmovupd %ymm4, 32(%rsi,%rax)

        addq    $64, %rax
.L8chk:
        cmpq    %r11, %rax
        jb      .L8

        # ---------------- rows: remainder, one at a time -----------------
        cmpq    %r10, %rax
        jae     .Lred
.L1:
        vmovsd  (%rdx,%rax), %xmm1      # M[i,j]
        vmovsd  (%r9,%rax), %xmm2       # z[i]
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm7, %xmm7     # scalar dot accumulator
        vmulsd  %xmm0, %xmm1, %xmm1     # w[j] * M[i,j]
        vmovsd  (%rsi,%rax), %xmm2      # g[i]
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%rax)
        addq    $8, %rax
        cmpq    %r10, %rax
        jb      .L1

        # ---------------- horizontal reduction -> h[j] -------------------
.Lred:
        vaddpd      %ymm9, %ymm8, %ymm8           # 8 partials -> 4
        vextractf128 $1, %ymm8, %xmm9             # upper 128 bits
        vaddpd      %xmm9, %xmm8, %xmm8           # 4 partials -> 2
        vunpckhpd   %xmm8, %xmm8, %xmm9
        vaddsd      %xmm9, %xmm8, %xmm8           # 2 partials -> 1
        vaddsd      %xmm7, %xmm8, %xmm8           # add the tail contributions
        vmovsd      %xmm8, (%r8)                  # h[j] = ...

        # ---------------- advance to the next column ---------------------
        addq    $8, %rdi                          # ++w
        addq    $8, %r8                           # ++h
        addq    %r10, %rdx                        # M += rows
        decq    %rcx                              # --cols
        jg      .Lcol

        vzeroupper
.Ldone:
        ret

        .size   fwd_bwd_apply, .-fwd_bwd_apply

        .section    .note.GNU-stack,"",@progbits
