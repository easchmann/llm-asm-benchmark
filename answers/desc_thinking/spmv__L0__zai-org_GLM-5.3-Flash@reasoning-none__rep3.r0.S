/*
 * spmv — sparse matrix–vector multiply, double precision, CSR format.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     [rsp+8] (first stack argument) = y
 *
 * ncols is not needed for the computation.
 * The accumulation order strictly follows the C reference loop
 * (s += val[k] * x[col[k]], one row at a time), so results are bit-identical.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        push    %rbx                    /* keep y across the loop */
        mov     16(%rsp), %rbx          /* rbx = y  (7th arg, [rsp+8] at entry) */
        mov     %rcx, %rsi              /* rsi = col (ncols is unused) */
        /* regs: rdi = rows left, rdx = &rowptr[i], r8 = val, r9 = x */

.Lrow:  /* ---- process row i ---- */
        mov     (%rdx), %r10            /* k   = rowptr[i]   */
        mov     8(%rdx), %rcx           /* end = rowptr[i+1] */
        sub     %r10, %rcx              /* rcx = number of nonzeros in this row */
        add     $8, %rdx                /* advance rowptr for next iteration */
        xorps   %xmm0, %xmm0            /* s = 0.0 */

        cmp     $2, %rcx
        jb      .Lone                   /* fewer than 2 nonzeros */

.Lpair: /* ---- two nonzeros per iteration (adds kept in original order) ---- */
        mov     (%rsi,%r10,8), %rax     /* c0 = col[k]   */
        mov     8(%rsi,%r10,8), %r11    /* c1 = col[k+1] */
        movsd   (%r9,%rax,8), %xmm1     /* x[c0] */
        movsd   (%r9,%r11,8), %xmm2     /* x[c1] */
        mulsd   (%r8,%r10,8), %xmm1     /* * val[k]   */
        mulsd   8(%r8,%r10,8), %xmm2    /* * val[k+1] */
        addsd   %xmm1, %xmm0            /* s += product k   */
        addsd   %xmm2, %xmm0            /* s += product k+1 */
        add     $2, %r10
        sub     $2, %rcx
        cmp     $2, %rcx
        jae     .Lpair

.Lone:  /* ---- remaining 0 or 1 nonzero ---- */
        test    %rcx, %rcx
        je      .Lstore
        mov     (%rsi,%r10,8), %rax     /* c = col[k] */
        movsd   (%r9,%rax,8), %xmm1     /* x[c] */
        mulsd   (%r8,%r10,8), %xmm1     /* * val[k] */
        addsd   %xmm1, %xmm0            /* s += product */

.Lstore:
        movsd   %xmm0, (%rbx)           /* y[i] = s */
        add     $8, %rbx
        dec     %rdi
        jne     .Lrow

        pop     %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
