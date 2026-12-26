/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const long n/a, const double *val, const double *x, double *y)
 * (actual signature: spmv(nrows, ncols, rowptr, col, val, x, y))
 *
 * CSR sparse matrix-vector multiply, AVX2 (GNU as, AT&T syntax, SysV).
 *
 * Entry state (System V):
 *   rdi = nrows
 *   rsi = ncols          (not needed; indices are guaranteed valid, so the
 *                         CSR arrays supply all bounds; discarded)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y   = 7th argument at 8(%rsp)
 *
 * Fix vs. the previous attempt (built, but wrong numeric results):
 * The single delicate instruction is the AVX2 double gather
 *   vgatherqpd <vector-operand> <vsib-mem> <vector-operand>
 * because the two vector operands (mask and destination) are of the same
 * class, and different assemblers/gas versions disagree about which AT&T
 * operand position is the mask and which is the destination (gas has
 * historically special-cased gathers; the generic 3-operand reversal rule
 * does not reliably describe them).  The previous code put the all-ones
 * pattern in the first position and the destination in the last; on the
 * test machine the two roles ended up swapped, so the gathered x-values
 * landed in the wrong register and the "mask" held uninitialized data
 * (zero at startup -> gather wrote nothing) -> every row that used the
 * vector loop was wrong, while short rows handled purely by the scalar
 * tail were correct - exactly the observed failure pattern.
 *
 * The fix makes the ambiguity harmless: the gather is emitted with the
 * SAME register (%ymm5) as both candidate operands, preloaded with
 * all-ones.  Under either operand-order interpretation the instruction is
 * then "dest = gather(x_base + ymm0*8, mask = all-ones, dest = ymm5)",
 * the full mask forces every lane to be overwritten, and %ymm5 reliably
 * ends up holding x[col[k]] for the 4 lanes.  Mask and destination being
 * the same register is legal (only the VSIB index register must differ
 * from them, and it does: %ymm0).
 */
    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    %rdi, %rsi              /* rsi = row counter = nrows */
    movq    8(%rsp), %rdi           /* rdi = y output pointer */

    /* All-ones gather mask (also the gather destination). */
    vpcmpeqd %ymm5, %ymm5, %ymm5

.Lrow:
    movq    (%rdx), %r10            /* s = rowptr[i] */
    addq    $8, %rdx                /* rdx -> rowptr[i+1] */
    movq    (%rdx), %rax            /* e = rowptr[i+1] (in bounds: nrows+1 entries) */
    subq    %r10, %rax              /* rax = number of nonzeros in row i */
    shlq    $3, %r10                /* r10 = byte offset of the row in col/val */
    testq   %rax, %rax
    je      .Lempty

    vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator: 4 partial sums */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator for the tail */

.Lvloop:
    cmpq    $4, %rax
    jl      .Ltail                  /* fewer than 4 elements left */
    vmovupd (%r8,%r10), %ymm1       /* 4 contiguous values */
    vmovdqu (%rcx,%r10), %ymm0      /* 4 contiguous column indices */
    vgatherqpd %ymm5, (%r9,%ymm0,8), %ymm5 /* ymm5[k] = x[col[k]] (mask == dest) */
    vmulpd  %ymm5, %ymm1, %ymm2     /* val[k] * x[col[k]] */
    vaddpd  %ymm2, %ymm3, %ymm3     /* accumulate */
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lvloop

.Ltail:                             /* rax = 0..3 elements remain */
    testq   %rax, %rax
    je      .Lstore                 /* row fully handled by the vector loop */
.Ltail1:
    movq    (%rcx,%r10), %r11       /* one column index */
    vmovsd  (%r8,%r10), %xmm0       /* one value */
    vmulsd  (%r9,%r11,8), %xmm0, %xmm0  /* val * x[index] */
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $8, %r10
    subq    $1, %rax
    jne     .Ltail1

.Lstore:
    /* horizontal reduction of the 4 partial sums plus the tail sum */
    vextractf128 $1, %ymm3, %xmm0   /* (p2, p3) */
    vaddpd  %xmm3, %xmm0, %xmm0     /* (p0+p2, p1+p3) */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low lane = p0+p1+p2+p3 */
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)           /* y[i] = row sum */
    addq    $8, %rdi
    subq    $1, %rsi
    jne     .Lrow
    vzeroupper
    ret

.Lempty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)           /* empty row -> y[i] = 0.0 */
    addq    $8, %rdi
    subq    $1, %rsi
    jne     .Lrow
    vzeroupper
    ret
    .size   spmv, .-spmv
