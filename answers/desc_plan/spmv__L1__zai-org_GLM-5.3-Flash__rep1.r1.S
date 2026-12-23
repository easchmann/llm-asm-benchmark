#
# spmv: y = A * x, where A is stored in CSR format.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows
#   rsi = ncols            (not needed: col[] holds valid indices)
#   rdx = rowptr           (nrows+1 entries)
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y            (7th argument, first stack slot)
#
# Build with:
#   gcc -c spmv.S
#
    .text
    .globl spmv
    .type  spmv, @function

spmv:
    /* r10 <- y (pointer to output array); read before any stack use */
    mov     8(%rsp), %r10

    /* Build the all-ones gather mask in ymm3 and clear the accumulator. */
    vpxor   %xmm3, %xmm3, %xmm3
    vpcmpeqd %ymm3, %ymm3, %ymm3        /* ymm3 = all ones (gather mask) */
    vpxor   %xmm2, %xmm2, %xmm2         /* ymm2/xmm2 = row accumulator   */

    /*
     * Offset rcx (col) and r8 (val) so that they point at element
     * rowptr[0].  Afterwards, since each row consumes exactly
     * rowptr[i+1]-rowptr[i] elements, rcx/r8 are already positioned
     * at the start of the next row when a row finishes (rowptr is
     * monotonic).  The loop body therefore needs no pointer adjustment
     * per row, and this also handles the (unusual) case rowptr[0] != 0.
     */
    mov     (%rdx), %rax
    lea     (%rcx,%rax,8), %rcx         /* col  + rowptr[0] */
    lea     (%r8,%rax,8),  %r8          /* val  + rowptr[0] */

.Lrow_loop:
    /*
     * Current row i:
     *   (%rdx)    = rowptr[i]     (start)
     *   8(%rdx)   = rowptr[i+1]   (end)
     *   %rcx      = col  + start
     *   %r8       = val  + start
     */
    mov     (%rdx), %rax                /* start = rowptr[i] */
    mov     8(%rdx), %r11               /* end   = rowptr[i+1] */
    sub     %rax, %r11                  /* n     = number of nonzeros */
    mov     %r11, %rsi                  /* save n for the tail count */
    shr     $2, %r11                    /* full 4-wide blocks = n >> 2 */

.Lvec_loop:
    test    %r11, %r11
    je      .Ltail

    vmovdqu (%rcx), %ymm0               /* 4 packed long column indices */
    vpcmpeqd %ymm3, %ymm3, %ymm3        /* regenerate mask: the gather
                                           instruction updates the mask
                                           register's elements */
    vgatherqpd %ymm3, (%r9,%ymm0,8), %ymm1   /* ymm1 = x[col[k..k+3]] */
    vmulpd  (%r8), %ymm1, %ymm0         /* ymm0 = val[k..k+3] * gathered */
    vaddpd  %ymm0, %ymm2, %ymm2         /* acc += product (lane-wise) */

    add     $32, %rcx
    add     $32, %r8
    dec     %r11
    jne     .Lvec_loop

.Ltail:
    and     $3, %rsi                    /* remaining elements = n & 3 */
    je      .Lstore

.Ltail_loop:
    mov     (%rcx), %rax                /* column index (long) */
    vmovsd  (%r9,%rax,8), %xmm1         /* x[col[k]] */
    vmovsd  (%r8), %xmm0                /* val[k] */
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2         /* acc += val[k] * x[col[k]] */

    add     $8, %rcx
    add     $8, %r8
    dec     %rsi
    jne     .Ltail_loop

.Lstore:
    /*
     * y[i] = total of the row.  The vector loop accumulates LANewise,
     * so a horizontal reduction over the 4 lanes of ymm2 is required
     * before storing (the scalar-tail contributions already sit in
     * lane 0 and are included by the reduction).  For an empty row the
     * freshly zeroed accumulator reduces to 0, which is stored, as
     * required for output-only y.
     */
    vextractf128 $1, %ymm2, %xmm0       /* xmm0 = [a2, a3] */
    vaddpd  %xmm2, %xmm0, %xmm0         /* xmm0 = [a0+a2, a1+a3] */
    vhaddpd %xmm0, %xmm0, %xmm0         /* xmm0[63:0] = (a0+a2)+(a1+a3) */
    vmovsd  %xmm0, (%r10)               /* y[i] = row sum */

    add     $8, %rdx                    /* next rowptr entry pair */
    add     $8, %r10                    /* next y element */
    vpxor   %xmm2, %xmm2, %xmm2         /* clear accumulator for next row */
    dec     %rdi
    jne     .Lrow_loop

    vzeroupper
    ret

    .size spmv, .-spmv
