# fwd_bwd_apply: fuse of the two products g = M*w and h = M^T*z in one
# pass over the column-major matrix M.
#
#   void fwd_bwd_apply(const double *w, double *g, const double *M,
#                      long cols, double *h, const double *z, long rows);
#
# Per column j the contiguous run M[j*rows .. j*rows+rows-1] is read once:
#   g[i] += M[j*rows+i] * w[j]      (rows-wide SIMD accumulate)
#   h[j]  = sum_i M[j*rows+i] * z[i](column dot product)
#
# Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).

        .text
        .globl  fwd_bwd_apply
        .type   fwd_bwd_apply, @function
        .p2align 4
fwd_bwd_apply:
        .cfi_startproc

        # System V AMD64 ABI:
        #   rdi     const double *w   (cols)
        #   rsi     double       *g   (rows)  output
        #   rdx     const double *M   (rows*cols, column major)
        #   rcx     long             cols
        #   r8      double       *h   (cols)  output
        #   r9      const double *z   (rows)
        #   8(%rsp) long             rows
        #
        # Register plan (no callee-saved registers are touched):
        #   rax = &M[j*rows]  r11 = rows       r10 = row index i
        #   rdx = rows - i    rcx = cols left  rsi = g base   r9 = z base
        #   rdi = &w[j]       r8  = &h[j]
        #   ymm6 = w[j] broadcast
        #   ymm7/ymm5 = dot product accumulators (4 lanes each)
        #   xmm0 lanes 0,1 = dot product accumulator for the row tails

        movq    8(%rsp), %r11           # r11 = rows
        movq    %rdx, %rax              # rax = M (current column)

        # ---------------- g = 0 ----------------
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
        movq    %r11, %rdx
        .p2align 4
.Lclr4:
        cmpq    $4, %rdx
        jb      .Lclr2
        vmovupd %ymm0, (%rsi,%r10,8)
        addq    $4, %r10
        subq    $4, %rdx
        jmp     .Lclr4
.Lclr2:
        cmpq    $2, %rdx
        jb      .Lclr1
        vmovupd %xmm0, (%rsi,%r10,8)
        addq    $2, %r10
        subq    $2, %rdx
.Lclr1:
        testq   %rdx, %rdx
        jz      .Lclr_done
        vmovsd  %xmm0, (%rsi,%r10,8)
.Lclr_done:

        # ---------------- loop over columns ----------------
        .p2align 4
.Lcol:
        vbroadcastsd (%rdi), %ymm6      # ymm6 = w[j] in all lanes
        vxorpd  %ymm0, %ymm0, %ymm0     # tail dot accumulator (lanes 0,1)
        vxorpd  %ymm5, %ymm5, %ymm5     # dot accumulator B
        vxorpd  %ymm7, %ymm7, %ymm7     # dot accumulator A
        xorq    %r10, %r10
        movq    %r11, %rdx

        # ---- 8 rows per iteration ----
        .p2align 4
.Lloop8:
        cmpq    $8, %rdx
        jb      .Lloop4
        vmovupd     (%rax,%r10,8),  %ymm1
        vmovupd     32(%rax,%r10,8), %ymm2
        vmulpd      (%r9,%r10,8),   %ymm1, %ymm3
        vaddpd      %ymm3, %ymm7, %ymm7
        vmulpd      32(%r9,%r10,8), %ymm2, %ymm3
        vaddpd      %ymm3, %ymm5, %ymm5
        vmulpd      %ymm1, %ymm6, %ymm3
        vaddpd      (%rsi,%r10,8),  %ymm3, %ymm4
        vmovupd     %ymm4, (%rsi,%r10,8)
        vmulpd      %ymm2, %ymm6, %ymm3
        vaddpd      32(%rsi,%r10,8), %ymm3, %ymm4
        vmovupd     %ymm4, 32(%rsi,%r10,8)
        addq    $8, %r10
        subq    $8, %rdx
        jmp     .Lloop8

        # ---- 4 rows ----
.Lloop4:
        cmpq    $4, %rdx
        jb      .Ltail2
        vmovupd     (%rax,%r10,8),  %ymm1
        vmulpd      (%r9,%r10,8),   %ymm1, %ymm3
        vaddpd      %ymm3, %ymm5, %ymm5
        vmulpd      %ymm1, %ymm6, %ymm3
        vaddpd      (%rsi,%r10,8),  %ymm3, %ymm4
        vmovupd     %ymm4, (%rsi,%r10,8)
        addq    $4, %r10
        subq    $4, %rdx

        # ---- 2 rows ----
.Ltail2:
        cmpq    $2, %rdx
        jb      .Ltail1
        vmovupd     (%rax,%r10,8),  %xmm1
        vmulpd      (%r9,%r10,8),   %xmm1, %xmm2
        vaddpd      %xmm2, %xmm0, %xmm0     # tail accumulator, lanes 0,1
        vmulpd      %xmm1, %xmm6, %xmm3     # xmm6 lanes hold w[j]
        vaddpd      (%rsi,%r10,8),  %xmm3, %xmm4
        vmovupd     %xmm4, (%rsi,%r10,8)
        addq    $2, %r10
        subq    $2, %rdx

        # ---- 1 row ----
.Ltail1:
        testq   %rdx, %rdx
        jz      .Lreduce
        vmovsd      (%rax,%r10,8),  %xmm1
        vmulsd      (%r9,%r10,8),   %xmm1, %xmm2
        vaddsd      %xmm2, %xmm0, %xmm0     # lane 0 accumulates, lane 1 kept
        vmulsd      %xmm1, %xmm6, %xmm3
        vaddsd      (%rsi,%r10,8),  %xmm3, %xmm4
        vmovsd      %xmm4, (%rsi,%r10,8)

        # ---- horizontal reduction: h[j] = dot(M(:,j), z) ----
.Lreduce:
        vaddpd      %ymm5, %ymm7, %ymm7     # A + B
        vextractf128 $1, %ymm7, %xmm1
        vaddpd      %xmm1, %xmm7, %xmm1     # [e0+e2, e1+e3]
        vaddpd      %xmm0, %xmm1, %xmm1     # + tail accumulator
        vunpckhpd   %xmm1, %xmm1, %xmm2     # xmm2[0] = xmm1[1]
        vaddsd      %xmm2, %xmm1, %xmm1     # xmm1[0] = total
        vmovsd      %xmm1, (%r8)            # h[j] = total

        # ---- next column ----
        leaq    (%rax,%r11,8), %rax         # M += rows elements
        addq    $8, %rdi                    # w += 1
        addq    $8, %r8                     # h += 1
        decq    %rcx
        jnz     .Lcol

        vzeroupper
        ret
        .cfi_endproc

        .size   fwd_bwd_apply, .-fwd_bwd_apply

        .section        .note.GNU-stack,"",@progbits
