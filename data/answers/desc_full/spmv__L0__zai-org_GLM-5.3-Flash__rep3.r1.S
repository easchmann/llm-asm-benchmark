    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 args: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
 *                      r8=val, r9=x, 8(%rsp)=y (first stack argument).
 *
 * Only plain SSE2 is used (no AVX/VEX, no gathers) so the code is correct
 * and portable on any x86-64 target.  ncols (rsi) is not needed and is
 * recycled as scratch.  All registers used are caller-saved, so there are
 * no pushes and no callee-saved registers to restore.
 */
spmv:
    mov     8(%rsp), %r10           /* r10 = y */
.Lrow:
    test    %rdi, %rdi
    je      .Ldone
    mov     (%rdx), %r11            /* r11 = k    = rowptr[i]   */
    mov     8(%rdx), %rax           /* rax = kend = rowptr[i+1] */
    pxor    %xmm4, %xmm4            /* s = 0 */
    .p2align 4
.Lvec:
    lea     2(%r11), %rsi
    cmp     %rax, %rsi
    ja      .Ltail                  /* fewer than 2 nonzeros left */
    mov     (%rcx,%r11,8), %rsi     /* rsi = col[k] */
    movsd   (%r9,%rsi,8), %xmm0     /* x[col[k]] */
    mov     8(%rcx,%r11,8), %rsi    /* rsi = col[k+1] */
    movsd   (%r9,%rsi,8), %xmm1     /* x[col[k+1]] */
    unpcklpd %xmm1, %xmm0           /* xmm0 = { x[col[k]], x[col[k+1]] } */
    movupd  (%r8,%r11,8), %xmm2     /* xmm2 = { val[k], val[k+1] } */
    mulpd   %xmm0, %xmm2            /* xmm2 = products */
    addpd   %xmm2, %xmm4            /* s += ... */
    add     $2, %r11
    jmp     .Lvec
    .p2align 4
.Ltail:                             /* 0 or 1 remaining nonzero */
    cmp     %rax, %r11
    jae     .Lstore
    mov     (%rcx,%r11,8), %rsi     /* rsi = col[k] */
    movsd   (%r8,%r11,8), %xmm0     /* val[k] */
    mulsd   (%r9,%rsi,8), %xmm0     /* val[k] * x[col[k]] */
    addsd   %xmm0, %xmm4            /* s += ... */
.Lstore:
    movsd   %xmm4, (%r10)           /* y[i] = s */
    add     $8, %r10                /* next y element */
    add     $8, %rdx                /* next rowptr entry */
    dec     %rdi
    jmp     .Lrow
.Ldone:
    ret
    .p2align 4
    .size   spmv, .-spmv
