# =============================================================================
# spmv.S - CSR sparse matrix-vector product  y = M * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
# Arguments:
#   rdi = nrows       rsi = ncols (unused)   rdx = rowptr   rcx = col
#   r8  = val         r9  = x                8(%rsp) = y    (7th arg, on stack)
#
# Per row i:   y[i] = sum_{k in [rowptr[i], rowptr[i+1])}  val[k] * x[col[k]]
#
# Strategy:
#   - Row pointers are walked in increasing order, so one running cursor
#     per element stream (col, val) plus the running element index k is
#     enough; k equals rowptr[i] at the top of every row iteration.
#   - The bulk of each row (multiples of 4 nonzeros) is processed with
#     AVX: 4 matrix values at a time, and VGATHERQPD (AVX2) fetches
#     x[col[k..k+3]] using the 64-bit column indices.  The gather uses
#     one register as both mask (all ones) and destination, which is the
#     canonical tied form of the gather instructions.
#   - The remaining 0..3 nonzeros are done by a scalar loop into xmm5.
#   - The 4 partial sums in ymm0 lanes are folded horizontally, the scalar
#     partial is added, and the total is stored to y[i] (empty rows store 0).
# =============================================================================

        .text
        .globl          spmv
        .type           spmv, @function
        .p2align        4
spmv:
        movq            8(%rsp), %rsi           /* %rsi = y (7th argument) */

        testq           %rdi, %rdi              /* safety: nrows >= 1, but guard anyway */
        jz              .Ls_done

        movq            (%rdx), %rax            /* %rax = k = rowptr[0] */
        leaq            (%rcx,%rax,8), %rcx     /* col cursor  = col + k */
        leaq            (%r8,%rax,8), %r8       /* val cursor  = val + k */

/* --------------------------------------------------------------------------
   Row loop.  Invariant on entry: %rax = k == rowptr[i],
   %rcx = col + k, %r8 = val + k, %rdx = &rowptr[i], %rsi = &y[i].
   -------------------------------------------------------------------------- */
        .p2align        4
.Ls_row:
        movq            8(%rdx), %r10           /* %r10 = end = rowptr[i+1] */
        addq            $8, %rdx                /* advance row pointer */
        vpxor           %xmm0, %xmm0, %xmm0     /* accumulator = 0.0 (clears all of ymm0) */

        movq            %r10, %r11
        subq            %rax, %r11              /* %r11 = end - k = nonzeros left */

/* ---- vector part: 4 nonzeros per iteration ------------------------------- */
.Ls_vec:
        cmpq            $4, %r11
        jb              .Ls_tail
        vmovdqu         (%rcx), %ymm2           /* col[k..k+3]    (4 x int64) */
        vmovupd         (%r8), %ymm1            /* val[k..k+3]    (4 x double) */
        vpcmpeqd        %ymm5, %ymm5, %ymm5     /* mask = all ones */
        vgatherqpd      %ymm5, (%r9,%ymm2,8), %ymm5   /* ymm5 = x[col[k..k+3]] */
        vmulpd          %ymm1, %ymm5, %ymm5     /* val * x[col] */
        vaddpd          %ymm5, %ymm0, %ymm0     /* acc (4 lanes) += */
        addq            $32, %rcx
        addq            $32, %r8
        addq            $4, %rax
        subq            $4, %r11
        jmp             .Ls_vec

/* ---- scalar part: remaining 1..3 nonzeros --------------------------------- */
.Ls_tail:
        vpxor           %xmm5, %xmm5, %xmm5     /* scalar partial = 0 */
.Ls_tloop:
        cmpq            %r10, %rax              /* k >= end ? */
        jae             .Ls_store
        movq            (%rcx), %r11            /* c = col[k] */
        vmovsd          (%r8), %xmm1            /* v = val[k] */
        vmulsd          (%r9,%r11,8), %xmm1, %xmm1    /* v *= x[c] */
        vaddsd          %xmm1, %xmm5, %xmm5     /* partial += v */
        addq            $8, %rcx
        addq            $8, %r8
        addq            $1, %rax
        jmp             .Ls_tloop

/* ---- horizontal reduction and store y[i] ---------------------------------- */
.Ls_store:
        vextractf128    $1, %ymm0, %xmm1        /* xmm1 = {P2, P3} */
        vaddpd          %xmm0, %xmm1, %xmm1     /* xmm1 = {P0+P2, P1+P3} */
        vpshufd         $0x0e, %xmm1, %xmm0     /* xmm0 = {P1+P3, P1+P3} */
        vaddsd          %xmm1, %xmm0, %xmm0     /* xmm0 = (P0+P2) + (P1+P3) */
        vaddsd          %xmm5, %xmm0, %xmm0     /* add scalar tail sum */
        vmovsd          %xmm0, (%rsi)           /* y[i] = total */
        addq            $8, %rsi                /* advance y */
        decq            %rdi
        jnz             .Ls_row

.Ls_done:
        vzeroupper
        ret
        .size           spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
