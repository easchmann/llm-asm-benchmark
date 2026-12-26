/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *          const double *val, const double *x, double *y)
 *
 * CSR sparse matrix-vector multiply, y = A * x.
 * AVX2 (incl. vgatherdpd), no FMA, no AVX-512. Leaf function, no calls.
 *
 * Note on AVX2 gathers: the mask operand of vgatherdpd is *updating*:
 * each element is cleared to zero after its data element has been
 * gathered.  The all-ones mask must therefore be re-created before
 * every gather (it cannot be set up once at function entry).
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        /* Register map (System V entry):
         *   rdi = nrows (row counter, counts down)
         *   rsi = ncols (unused algorithmically; reused as scratch)
         *   rdx = rowptr cursor
         *   rcx = col cursor
         *   r8  = val cursor
         *   r9  = x base
         *   rax = per-row nnz counter
         *   r10 = y cursor
         * Vectors:
         *   ymm0 = vector accumulator
         *   ymm7 = all-ones gather mask (re-created each gather)
         *   xmm6 = scalar tail accumulator
         */

        /* 7th argument (y) is at 8(%rsp) above the return address. */
        movq    8(%rsp), %r10

.Lrow_loop:
        movq    (%rdx), %rsi            /* start = rowptr[i]   */
        movq    8(%rdx), %rax           /* end   = rowptr[i+1] */
        subq    %rsi, %rax              /* rax = nnz for this row */

        vxorpd  %ymm0, %ymm0, %ymm0    /* vector accumulator = 0 */
        vxorpd  %xmm6, %xmm6, %xmm6    /* scalar tail accumulator = 0 */

        /* ---- vector loop: 4 nonzeros per iteration (nnz >= 4) ---- */
.Lvec_loop:
        cmpl    $4, %eax
        jl      .Lscalar_check

        /* Load two pairs of 64-bit column indices and pack the low
         * dwords: xmm1 = [c0, c1, c0, c1], xmm2 = [c2, c3, c2, c3]
         * (c0..c3 = col[k..k+3]); unpcklqdq then gives
         * xmm3 = [c0, c1, c2, c3], one 32-bit index per lane. */
        vmovupd (%rcx), %xmm1
        vmovupd 16(%rcx), %xmm2
        vpshufd $0x88, %xmm1, %xmm1     /* lanes: c0, c1, c0, c1 */
        vpshufd $0x88, %xmm2, %xmm2     /* lanes: c2, c3, c2, c3 */
        vpunpcklqdq %xmm2, %xmm1, %xmm3 /* lanes: c0, c1, c2, c3 */

        vmovupd (%r8), %ymm2            /* val[k..k+3], lane j = val[k+j] */

        /* Re-create the all-ones mask: AVX2 gathers zero the mask
         * elements of every successful lane, so the mask register
         * dies after each gather. */
        vpcmpeqd %ymm7, %ymm7, %ymm7

        /* ymm4[j] = x[col[k+j]] for j = 0..3 */
        vgatherdpd %ymm7, (%r9,%xmm3,8), %ymm4

        vmulpd  %ymm2, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        addq    $32, %rcx
        addq    $32, %r8
        subl    $4, %eax
        jmp     .Lvec_loop

        /* ---- scalar remainder loop: 0..3 remaining nonzeros ---- */
.Lscalar_check:
        testl   %eax, %eax
        je      .Lrow_done
.Lscalar_loop:
        movq    (%rcx), %rsi            /* full 64-bit column index */
        vmovsd  (%r8), %xmm5            /* val[k] */
        vmulsd  (%r9,%rsi,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        addq    $8, %rcx
        addq    $8, %r8
        decl    %eax
        jne     .Lscalar_loop

.Lrow_done:
        /* Horizontal reduction of the 4-lane vector accumulator:
         * xmm0 = [a0+a2, a1+a3] -> vhaddpd low lane = full sum. */
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        /* Add the scalar tail sum into the low lane. */
        vaddsd  %xmm6, %xmm0, %xmm0
        /* Store y[i]. */
        vmovsd  %xmm0, (%r10)

        addq    $8, %rdx                /* advance rowptr cursor */
        addq    $8, %r10                /* advance y cursor      */
        decl    %edi
        jne     .Lrow_loop

        ret
        .size   spmv, .-spmv
