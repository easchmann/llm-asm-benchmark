/* call-id: 851011 */
/* CSR sparse matrix-vector multiply: y = M * x
 *
 * void spmv(long nrows,          %rdi
 *           long ncols,          %rsi   (unused)
 *           const long   *rowptr,%rdx
 *           const long   *col,   %rcx
 *           const double *val,   %r8
 *           const double *x,     %r9
 *           double       *y)     24(%rsp) after the two pushes
 *
 * Register allocation inside the loops:
 *   %rdi = nrows        %rdx = rowptr      %rcx = col
 *   %r8  = val          %r9  = x           %rbx = y
 *   %rbp = i (row)      %rax = k (nz idx)  %rsi = remaining nz in row
 *   %r10 = scratch
 */

    .text
    .globl  spmv
    .type   spmv,@function
spmv:
    pushq   %rbx
    pushq   %rbp

    movq    24(%rsp), %rbx          /* y */

    testq   %rdi, %rdi
    jle     .Lend

    xorl    %ebp, %ebp              /* i = 0 */
    movq    (%rdx), %rax            /* k = rowptr[0] */

.Lrow:
    movq    8(%rdx,%rbp,8), %rsi    /* rowptr[i+1] */
    subq    %rax, %rsi              /* count = rowptr[i+1] - k */

    vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 = 0 (zeroes full ymm0) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* acc1 = 0 (zeroes full ymm5) */

    cmpq    $8, %rsi
    jl      .Lcheck4

    /* ---- main loop: 8 nonzeros per iteration, 2 accumulators ---- */
    .align  16
.Lvec8:
    vmovdqu (%rcx,%rax,8), %ymm1            /* 4 column indices */
    vpcmpeqd %ymm3, %ymm3, %ymm3            /* all-ones gather mask */
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2  /* x[col[k..k+3]] */

    vmovdqu 32(%rcx,%rax,8), %ymm4          /* next 4 column indices */
    vpcmpeqd %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm3, (%r9,%ymm4,8), %ymm6  /* x[col[k+4..k+7]] */

    vmulpd  (%r8,%rax,8), %ymm2, %ymm2      /* * val[k..k+3] */
    vmulpd  32(%r8,%rax,8), %ymm6, %ymm6    /* * val[k+4..k+7] */

    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm5, %ymm5

    addq    $8, %rax
    subq    $8, %rsi
    cmpq    $8, %rsi
    jge     .Lvec8

.Lcheck4:
    vaddpd  %ymm5, %ymm0, %ymm0

    cmpq    $4, %rsi
    jl      .Lhoriz

    /* ---- one 4-wide block ---- */
    vmovdqu (%rcx,%rax,8), %ymm1
    vpcmpeqd %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2
    vmulpd  (%r8,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    subq    $4, %rsi

.Lhoriz:
    /* horizontal sum of ymm0 into xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rsi, %rsi
    jle     .Lstore

    /* ---- scalar remainder (0..3 elements) ---- */
    .align  16
.Lscal:
    movq    (%rcx,%rax,8), %r10     /* j = col[k] */
    vmovsd  (%r9,%r10,8), %xmm1     /* x[j] */
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    subq    $1, %rsi
    jnz     .Lscal

.Lstore:
    vmovsd  %xmm0, (%rbx,%rbp,8)    /* y[i] = acc */

    addq    $1, %rbp
    cmpq    %rdi, %rbp
    jl      .Lrow

.Lend:
    vzeroupper
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
