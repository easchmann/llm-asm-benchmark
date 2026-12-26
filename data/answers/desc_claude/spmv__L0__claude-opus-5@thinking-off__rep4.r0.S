    .text
    .globl  spmv
    .type   spmv, @function

/*
 * void spmv(long nrows,            %rdi
 *           long ncols,            %rsi
 *           const long *rowptr,    %rdx
 *           const long *col,       %rcx
 *           const double *val,     %r8
 *           const double *x,       %r9
 *           double *y)             16(%rsp)
 */

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10          /* y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %r12            /* k = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r13    /* end = rowptr[i+1] */

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator 0 */
    vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator 1 */

    movq    %r13, %r14
    subq    %r12, %r14              /* n = end - k */
    jle     .Lstore                 /* empty row (or malformed) */

    movq    %r12, %rbx              /* current index k */

    /* ---- 8-at-a-time main loop ---- */
    cmpq    $8, %r14
    jl      .Lvec4_check

    leaq    -8(%r13), %r15          /* limit for 8-wide */
.Lvec8:
    vmovdqu (%rcx,%rbx,8), %ymm3        /* col[k..k+3] */
    vmovdqu 32(%rcx,%rbx,8), %ymm4      /* col[k+4..k+7] */
    vpcmpeqd %ymm5, %ymm5, %ymm5        /* all-ones mask */
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8
    vgatherqpd %ymm5, (%r9,%ymm3,8), %ymm7
    vgatherqpd %ymm6, (%r9,%ymm4,8), %ymm8
    vmovupd (%r8,%rbx,8), %ymm9         /* val[k..k+3] */
    vmovupd 32(%r8,%rbx,8), %ymm10      /* val[k+4..k+7] */
    vfmadd231pd %ymm9, %ymm7, %ymm1
    vfmadd231pd %ymm10, %ymm8, %ymm2
    addq    $8, %rbx
    cmpq    %r15, %rbx
    jle     .Lvec8

.Lvec4_check:
    /* ---- 4-at-a-time ---- */
    leaq    -4(%r13), %r15
    cmpq    %r15, %rbx
    jg      .Ltail

.Lvec4:
    vmovdqu (%rcx,%rbx,8), %ymm3
    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %ymm7, %ymm7, %ymm7
    vgatherqpd %ymm5, (%r9,%ymm3,8), %ymm7
    vmovupd (%r8,%rbx,8), %ymm9
    vfmadd231pd %ymm9, %ymm7, %ymm1
    addq    $4, %rbx
    cmpq    %r15, %rbx
    jle     .Lvec4

.Ltail:
    /* ---- scalar remainder ---- */
    cmpq    %r13, %rbx
    jge     .Lreduce
.Ltail_loop:
    movq    (%rcx,%rbx,8), %rax         /* col[k] */
    vmovsd  (%r9,%rax,8), %xmm4         /* x[col[k]] */
    vmulsd  (%r8,%rbx,8), %xmm4, %xmm4  /* * val[k] */
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jl      .Ltail_loop

.Lreduce:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)        /* y[i] = s */

    movq    %r13, %r12                  /* k = rowptr[i+1] */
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
