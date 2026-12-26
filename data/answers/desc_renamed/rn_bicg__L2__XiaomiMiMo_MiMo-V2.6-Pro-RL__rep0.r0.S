# ---------------------------------------------------------------------------
# void fwd_bwd_apply(const double *w, double *g, const double *M,
#                    long cols, double *h, const double *z, long rows);
#
#   computes   g = M   * w   (length rows)
#              h = M^T * z   (length cols)
#
#   M is rows x cols, column-major:   M(i,j) == M[j*rows + i]
#
#   The matrix is traversed exactly once, one column at a time:
#
#       for (j = 0; j < cols; ++j) {
#           double wj = w[j], d = 0;
#           for (i = 0; i < rows; ++i) {
#               double mij = M[j*rows + i];
#               d    += z[i] * mij;      /* fwd part -> h */
#               g[i] += wj  * mij;       /* bwd part -> g */
#           }
#           h[j] = d;
#       }
#
# System V AMD64:
#       rdi = w , rsi = g , rdx = M , rcx = cols , r8 = h , r9 = z
#       8(%rsp) = rows   (7th argument)
#
# Only caller saved GPRs/xmm/ymm registers are used.  No calls are made and
# no stack frame is built.  All memory accesses go through *upd/scalar moves,
# so no alignment of any array is assumed.  Instruction sets used: SSE2, AVX.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  fwd_bwd_apply
        .type   fwd_bwd_apply, @function
fwd_bwd_apply:
        movq    8(%rsp), %r10           # r10 = rows   (7th argument)
        testq   %rcx, %rcx              # cols > 0 ?
        jle     .Lend
        testq   %r10, %r10              # rows > 0 ?
        jle     .Lend

        shlq    $3, %r10                # r10 = rows*8  = bytes per column
        movq    %r10, %r11
        andq    $-64, %r11              # r11 = bytes consumed 8 at a time

        # ---------------- loop over the columns of M --------------------
.Lcol:
        vbroadcastsd (%rdi), %ymm0      # ymm0 = w[j] in all four lanes
        vxorpd  %ymm8, %ymm8, %ymm8     # dot accumulators (group 0)
        vxorpd  %ymm9, %ymm9, %ymm9     # dot accumulators (group 1)
        vxorpd  %ymm7, %ymm7, %ymm7     # scalar accumulator for the tail
        xorq    %rax, %rax              # byte offset of row i

        # ---------------- rows: 8 per iteration ------------------------
        jmp     .L8chk
        .p2align 4
.L8:
        vmovupd (%rdx,%rax), %ymm1      # M column, rows i..i+3
        vmovupd 32(%rdx,%rax), %ymm2    # M column, rows i+4..i+7
        vmovupd (%r9,%rax), %ymm3       # z rows i..i+3
        vmovupd 32(%r9,%rax), %ymm4     # z rows i+4..i+7

        vmulpd  %ymm3, %ymm1, %ymm5     # z * M
        vmulpd  %ymm4, %ymm2, %ymm6
        vaddpd  %ymm5, %ymm8, %ymm8     # accumulate dot product
        vaddpd  %ymm6, %ymm9, %ymm9

        vmulpd  %ymm0, %ymm1, %ymm5     # w[j] * M
        vmulpd  %ymm0, %ymm2, %ymm6
        vmovupd (%rsi,%rax), %ymm1      # g (read-modify-write)
        vmovupd 32(%rsi,%rax), %ymm2
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi,%rax)
        vmovupd %ymm2, 32(%rsi,%rax)

        addq    $64, %rax
.L8chk:
        cmpq    %r11, %rax
        jb      .L8

        # ---------------- rows: remainder, one at a time ---------------
        cmpq    %r10, %rax
        jae     .Lred
.L1:
        vmovsd  (%rdx,%rax), %xmm1      # M[i,j]
        vmovsd  (%r9,%rax), %xmm2       # z[i]
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm7, %xmm7     # scalar dot accumulator
        vmulsd  %xmm0, %xmm1, %xmm1     # w[j] * M[i,j]
        vmovsd  (%rsi,%rax), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%rax)
        addq    $8, %rax
        cmpq    %r10, %rax
        jb      .L1

        # ---------------- horizontal reduction -> h[j] -----------------
.Lred:
        vaddpd      %ymm9, %ymm8, %ymm8         # 8 partials -> 4
        vextractf128 $1, %ymm8, %xmm9           # upper 128 bits
        vaddpd      %xmm9, %xmm8, %xmm8         # 4 partials -> 2
        vunpckhpd   %xmm8, %xmm8, %xmm9
        vaddsd      %xmm9, %xmm8, %xmm8         # 2 partials -> 1
        vaddsd      %xmm7, %xmm8, %xmm8         # add tail contributions
        vmovsd      %xmm8, (%r8)                # h[j] = ...

        # ---------------- advance to the next column -------------------
        addq    $8, %rdi                        # ++w
        addq    $8, %r8                         # ++h
        addq    %r10, %rdx                      # M += rows
        decq    %rcx                            # --cols
        jg      .Lcol

        vzeroupper
.Lend:
        ret

        .size   fwd_bwd_apply, .-fwd_bwd_apply

        .section    .note.GNU-stack,"",@progbits
