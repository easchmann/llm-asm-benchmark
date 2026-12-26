/* spmv: y = A*x, A in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 * r8 = val, r9 = x, 8(%rsp) = y
 *
 * Uses AVX2 (vgatherqpd) to gather x[col[k]] four at a time.
 * Main loop processes 8 nonzeros per iteration with two independent
 * accumulators, followed by a 4-wide step and a scalar tail.
 */

    .text
    .globl  spmv
    .type   spmv,@function
spmv:
    pushq   %rbx
    pushq   %rbp

    movq    24(%rsp), %r10          /* y */

    testq   %rdi, %rdi
    jle     .Ldone
    xorl    %r11d, %r11d            /* i = 0 */

.Lrow:
    movq    (%rdx,%r11,8), %rax     /* k   = rowptr[i]   */
    movq    8(%rdx,%r11,8), %rbx    /* end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 = 0 (also zeroes upper ymm0) */
    vxorpd  %xmm1, %xmm1, %xmm1     /* acc1 = 0 */
    subq    %rax, %rbx              /* count = end - k */
    jle     .Lstore                 /* empty row -> y[i] = 0 */

    cmpq    $8, %rbx
    jl      .Lv4chk

    .p2align 4
.Lv8:
    vmovdqu  (%rcx,%rax,8), %ymm2           /* 4 column indices */
    vmovdqu  32(%rcx,%rax,8), %ymm3         /* next 4 indices   */
    vpcmpeqd %ymm6, %ymm6, %ymm6            /* gather mask = all ones */
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vxorpd   %xmm4, %xmm4, %xmm4
    vxorpd   %xmm5, %xmm5, %xmm5
    vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm4  /* x[col[k..k+3]]   */
    vgatherqpd %ymm7, (%r9,%ymm3,8), %ymm5  /* x[col[k+4..k+7]] */
    vmulpd   (%r8,%rax,8), %ymm4, %ymm4     /* * val[k..k+3]    */
    vmulpd   32(%r8,%rax,8), %ymm5, %ymm5   /* * val[k+4..k+7]  */
    vaddpd   %ymm4, %ymm0, %ymm0
    vaddpd   %ymm5, %ymm1, %ymm1
    addq     $8, %rax
    subq     $8, %rbx
    cmpq     $8, %rbx
    jge      .Lv8

.Lv4chk:
    vaddpd  %ymm1, %ymm0, %ymm0
    cmpq    $4, %rbx
    jl      .Lreduce

    vmovdqu  (%rcx,%rax,8), %ymm2
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vxorpd   %xmm4, %xmm4, %xmm4
    vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm4
    vmulpd   (%r8,%rax,8), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    addq     $4, %rax
    subq     $4, %rbx

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd       %xmm2, %xmm0, %xmm0
    vunpckhpd    %xmm0, %xmm0, %xmm2
    vaddsd       %xmm2, %xmm0, %xmm0

    testq   %rbx, %rbx
    jle     .Lstore

    .p2align 4
.Lsc:
    movq    (%rcx,%rax,8), %rbp             /* col[k] */
    vmovsd  (%r9,%rbp,8), %xmm2             /* x[col[k]] */
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2      /* * val[k]  */
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    subq    $1, %rbx
    jnz     .Lsc

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
