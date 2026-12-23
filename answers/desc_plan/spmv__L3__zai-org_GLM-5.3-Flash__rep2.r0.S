/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix - vector multiply, AVX2 (256-bit) with vgatherqpd.
 *
 * SysV entry state:
 *   rdi = nrows
 *   rsi = ncols          (not needed; bounds come from the CSR arrays)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y   = first stack argument at 8(%rsp)
 *
 * Internal assignment:
 *   rsi = row counter (counts down)
 *   rdi = y write pointer
 *   rdx = pointer to rowptr[i], advanced by 8 per row
 *   rcx = col base, r8 = val base, r9 = x base (constant)
 *   r10 = per-row col pointer, r11 = per-row val pointer
 *   rax = per-row nonzero count / scratch
 *   ymm0/1/2 scratch, ymm3 vector accumulator, xmm4 scalar accumulator
 *   ymm6 = all-ones gather mask (kept for the whole function)
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    %rdi, %rsi              /* row counter = nrows  (rdi then reused) */
    movq    8(%rsp), %rdi           /* y output pointer */

    /* Build an all-ones mask in ymm6: zero first so the self-compare
       cannot be spoiled by NaN garbage in the uninitialized register. */
    vxorpd  %ymm6, %ymm6, %ymm6
    vcmpeqpd %ymm6, %ymm6, %ymm6    /* every qword lane = 0xFFFFFFFFFFFFFFFF */

.Lrow:
    movq    (%rdx), %rax            /* s = rowptr[i] */
    cmpq    %rax, 8(%rdx)           /* rowptr[i+1] vs s */
    leaq    (%rcx,%rax,8), %r10     /* col  + s  (byte addressing) */
    leaq    (%r8,%rax,8), %r11      /* val  + s */
    leaq    8(%rdx), %rdx           /* advance to rowptr[i+1] (no flag change) */
    je      .Lempty

    movq    (%rdx), %rax            /* e = rowptr[i+1] */
    subq    -8(%rdx), %rax          /* count = e - s */

    vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator, 4 partial sums */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator */

.Lvloop:
    cmpq    $4, %rax
    jl      .Ltail
    vmovupd (%r11), %ymm1           /* 4 contiguous doubles from val */
    vmovdqu (%r10), %ymm0           /* 4 contiguous long column indices */
    vgatherqpd %ymm2, (%r9,%ymm0,8), %ymm6   /* x[col[k]] for all 4 lanes */
    vmulpd  %ymm1, %ymm2, %ymm2     /* val * x */
    vaddpd  %ymm2, %ymm3, %ymm3     /* accumulate */
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Lvloop

.Ltail:
    pushq   %rdx                    /* save rowptr pointer; rdx used below */
.Ltloop:
    movq    (%r10), %rdx            /* one column index */
    vmovsd  (%r11), %xmm0           /* one value */
    vmulsd  (%r9,%rdx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $8, %r10
    addq    $8, %r11
    subq    $1, %rax
    jne     .Ltloop
    popq    %rdx

.Lstore:
    /* horizontal add of the 4 vector partial sums into the scalar sum */
    vextractf128 $1, %ymm3, %xmm0   /* lanes 2,3 */
    vaddpd  %xmm3, %xmm0, %xmm0     /* (p0+p2, p1+p3) */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low lane = p0+p1+p2+p3 */
    vaddsd  %xmm0, %xmm4, %xmm4     /* plus scalar tail sum */
    vmovsd  %xmm4, (%rdi)
    addq    $8, %rdi
    subq    $1, %rsi
    jne     .Lrow
    vzeroupper
    ret

.Lempty:
    vxorpd  %xmm4, %xmm4, %xmm4     /* empty row -> y[i] = 0.0 */
    vmovsd  %xmm4, (%rdi)
    addq    $8, %rdi
    subq    $1, %rsi
    jne     .Lrow
    vzeroupper
    ret
    .size   spmv, .-spmv
