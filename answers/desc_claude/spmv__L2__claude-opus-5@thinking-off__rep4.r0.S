    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows,            %rdi
             long ncols,            %rsi
             const long *rowptr,    %rdx
             const long *col,       %rcx
             const double *val,     %r8
             const double *x,       %r9
             double *y)             16(%rsp) */

spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %r12            /* start = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r13    /* end = rowptr[i+1] */
    movq    %r12, %rbx              /* j = start */

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */

    movq    %r13, %r14
    subq    %rbx, %r14              /* len = end - start */
    cmpq    $4, %r14
    jl      .Ltail_setup

    /* ---- vector part: process 4 nonzeros at a time ---- */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator */

    movq    %r13, %r15
    subq    $4, %r15                /* last index allowing full 4-block */

.Lvec_loop:
    vmovdqu (%rcx,%rbx,8), %ymm2    /* 4 column indices (long) */
    vmovupd (%r8,%rbx,8), %ymm3     /* 4 values */
    vpcmpeqd %ymm4, %ymm4, %ymm4    /* all-ones mask */
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm5
    vfmadd231pd %ymm5, %ymm3, %ymm1

    addq    $4, %rbx
    cmpq    %r15, %rbx
    jle     .Lvec_loop

    /* horizontal sum of ymm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

.Ltail_setup:
    cmpq    %r13, %rbx
    jge     .Lstore

.Ltail_loop:
    movq    (%rcx,%rbx,8), %rbp     /* col[j] */
    vmovsd  (%r8,%rbx,8), %xmm3     /* val[j] */
    vmulsd  (%r9,%rbp,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jl      .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    /* y[i] */

    movq    %r13, %r12              /* start = end */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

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
