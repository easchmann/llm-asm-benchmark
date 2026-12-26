    .text
    .globl  spmv
    .type   spmv, @function

/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows
 * rsi = ncols
 * rdx = rowptr
 * rcx = col
 * r8  = val
 * r9  = x
 * [rsp+8] = y
 */
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10          /* r10 = y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* r11 = i = 0 */
    movq    (%rdx), %rbx            /* rbx = rowptr[0] */

.Lrow_loop:
    movq    %rbx, %r12                      /* r12 = start = rowptr[i]   */
    movq    8(%rdx,%r11,8), %rbx            /* rbx = rowptr[i+1] (next start) */
    movq    %rbx, %r13                      /* r13 = end */

    vxorpd  %xmm0, %xmm0, %xmm0             /* scalar accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1             /* vector accumulator */

    movq    %r13, %r14
    subq    %r12, %r14                      /* r14 = nnz in row */
    jle     .Lstore                         /* empty row (or malformed) */

    /* ---- vector part: 4 nonzeros per iteration ---- */
    movq    %r14, %r15
    andq    $-4, %r15                       /* r15 = count rounded down to 4 */
    jz      .Ltail_setup

    addq    %r12, %r15                      /* r15 = vector end index */
    movq    %r12, %rax                      /* rax = k */

    .p2align 4
.Lvec_loop:
    vmovdqu (%rcx,%rax,8), %ymm2            /* 4 column indices (64-bit) */
    vmovupd (%r8,%rax,8), %ymm3             /* 4 values */
    vpcmpeqd %ymm4, %ymm4, %ymm4            /* all-ones mask */
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm5  /* x[col[k..k+3]] */
    vfmadd231pd %ymm3, %ymm5, %ymm1
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lvec_loop

    movq    %rax, %r12                      /* remaining start */

.Ltail_setup:
    /* ---- scalar tail ---- */
    cmpq    %r13, %r12
    jae     .Lreduce

    .p2align 4
.Ltail_loop:
    movq    (%rcx,%r12,8), %rax             /* col index */
    vmovsd  (%r8,%r12,8), %xmm2             /* val */
    vmulsd  (%r9,%rax,8), %xmm2, %xmm2      /* * x[col] */
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r12
    cmpq    %r13, %r12
    jb      .Ltail_loop

.Lreduce:
    /* horizontal sum of ymm1 into xmm1, add scalar accumulator */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    addq    $1, %r11
    cmpq    %rdi, %r11
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
