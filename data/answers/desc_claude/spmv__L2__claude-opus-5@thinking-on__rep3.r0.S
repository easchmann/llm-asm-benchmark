/* call-id: 356318 */
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows
 * rsi = ncols        (unused)
 * rdx = rowptr
 * rcx = col
 * r8  = val
 * r9  = x
 * 8(%rsp) = y        (16(%rsp) after the push below)
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10          /* y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */

    .p2align 4
.Lrow:
    movq    (%rdx,%r11,8), %rax     /* p   = rowptr[i]   */
    movq    8(%rdx,%r11,8), %rbx    /* end = rowptr[i+1] */
    movq    %rbx, %rsi
    subq    %rax, %rsi              /* n = number of nonzeros in this row */

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */
    vxorpd  %xmm1, %xmm1, %xmm1     /* vector accumulator 0 (ymm1) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* vector accumulator 1 (ymm5) */

    subq    $8, %rsi
    jl      .Lafter8

    .p2align 4
.Lvec8:
    vmovdqu (%rcx,%rax,8), %ymm2            /* 4 column indices */
    vmovdqu 32(%rcx,%rax,8), %ymm6          /* next 4 column indices */
    vpcmpeqd %ymm3, %ymm3, %ymm3            /* all-ones gather mask */
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm8, %xmm8, %xmm8
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4  /* x[col[j..j+3]] */
    vgatherqpd %ymm7, (%r9,%ymm6,8), %ymm8  /* x[col[j+4..j+7]] */
    vmulpd  (%r8,%rax,8), %ymm4, %ymm4
    vmulpd  32(%r8,%rax,8), %ymm8, %ymm8
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm5, %ymm5
    addq    $8, %rax
    subq    $8, %rsi
    jge     .Lvec8

.Lafter8:
    addq    $8, %rsi                /* restore remaining count */
    cmpq    $4, %rsi
    jl      .Ltail

    vmovdqu (%rcx,%rax,8), %ymm2
    vpcmpeqd %ymm3, %ymm3, %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4
    vmulpd  (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $4, %rax
    subq    $4, %rsi

.Ltail:
    testq   %rsi, %rsi
    jle     .Lreduce

    .p2align 4
.Lt1:
    movq    (%rcx,%rax,8), %rbx             /* c = col[j] */
    vmovsd  (%r9,%rbx,8), %xmm2             /* x[c] */
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2      /* val[j] * x[c] */
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    decq    %rsi
    jnz     .Lt1

.Lreduce:
    vaddpd  %ymm5, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
