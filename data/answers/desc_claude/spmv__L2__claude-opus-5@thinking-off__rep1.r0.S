    .text
    .globl spmv
    .type spmv, @function

/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 *   rdi = nrows
 *   rsi = ncols        (unused)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y   (on entry)
 */

spmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    40(%rsp), %r10          /* y : 4 pushes (32) + return addr (8) */

    testq   %rdi, %rdi
    jle     .Lfinish

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %r12            /* p = rowptr[0] */

.Lrow:
    movq    8(%rdx,%r11,8), %r13    /* end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */
    vxorpd  %xmm1, %xmm1, %xmm1     /* vector accumulator (ymm1 zeroed) */

    movq    %r13, %r14
    subq    %r12, %r14              /* n = end - p */
    jle     .Lstore                 /* empty row */

    movq    %r14, %r15
    andq    $-4, %r15               /* n4 = n & ~3 */
    jz      .Ltail
    addq    %r12, %r15              /* vend = p + n4 */

.Lvec:
    vmovdqu (%rcx,%r12,8), %ymm2    /* 4 column indices (64-bit) */
    vxorpd  %ymm3, %ymm3, %ymm3     /* gather destination */
    vpcmpeqd %ymm4, %ymm4, %ymm4    /* all-ones gather mask */
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3   /* x[col[p..p+3]] */
    vmovupd (%r8,%r12,8), %ymm5     /* val[p..p+3] */
    vfmadd231pd %ymm3, %ymm5, %ymm1 /* acc += val * xgath */

    addq    $4, %r12
    cmpq    %r15, %r12
    jb      .Lvec

.Ltail:
    cmpq    %r13, %r12
    jae     .Lreduce

.Ltail_loop:
    movq    (%rcx,%r12,8), %rax     /* j = col[p] */
    vmovsd  (%r9,%rax,8), %xmm2     /* x[j] */
    vmulsd  (%r8,%r12,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r12
    cmpq    %r13, %r12
    jb      .Ltail_loop

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    /* y[i] */
    movq    %r13, %r12              /* p = end */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jb      .Lrow

.Lfinish:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
