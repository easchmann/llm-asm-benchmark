/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix-vector multiply, AVX2 (GNU as, AT&T syntax, SysV).
 *
 * Entry state (System V):
 *   rdi = nrows
 *   rsi = ncols          (not needed; bounds come from the CSR arrays)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y   = 7th argument at 8(%rsp)
 *
 * Fixes vs. the previous attempt:
 *  - The scalar tail loop was entered with count == 0 after the vector
 *    loop consumed the row exactly (count % 4 == 0), causing reads past
 *    the end of the row (garbage column indices -> SIGSEGV).  A zero
 *    check has been added at the tail entry.
 *  - In AT&T syntax the AVX2 gather operands are: MASK, mem(VSIB), DEST
 *    (gas reverses the Intel order "dest, mem, mask").  The previous code
 *    wrote dest first, so gas silently treated the uninitialized register
 *    as the mask and the all-ones register as the destination -> garbage
 *    products.  Now written in the correct order, with a 128-bit mask as
 *    required for VGATHERQPD ymm, vm64y: (dest, index, mask) are ymm6,
 *    ymm0, xmm5 - three different registers, as mandated by the ISA.
 */
    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    %rdi, %rsi              /* rsi = row counter = nrows */
    movq    8(%rsp), %rdi           /* rdi = y output pointer */

    /* Build the all-active gather mask once: 0==0 is true for every lane. */
    vpcmpeqd %xmm5, %xmm5, %xmm5    /* xmm5 = all ones (low 4 bits active) */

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
    vgatherqpd %xmm5, (%r9,%ymm0,8), %ymm6 /* ymm6[k] = x[x_ptr + 8*col[k]] */
    vmulpd  %ymm1, %ymm6, %ymm2     /* val[k] * x[col[k]] */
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
