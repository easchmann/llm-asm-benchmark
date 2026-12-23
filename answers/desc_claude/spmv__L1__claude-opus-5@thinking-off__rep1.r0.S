    .text
    .globl spmv
    .type spmv, @function

/*
 * void spmv(long nrows,            %rdi
 *           long ncols,            %rsi  (unused)
 *           const long *rowptr,    %rdx
 *           const long *col,       %rcx
 *           const double *val,     %r8
 *           const double *x,       %r9
 *           double *y)             8(%rsp) at entry
 */
spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* y = 6*8 (saved regs) + 8 (ret addr) */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %rax            /* k = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r13    /* end = rowptr[i+1] */

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator (4 lanes) */

    movq    %r13, %r14
    subq    %rax, %r14              /* len = end - k */
    jle     .Lrow_store             /* empty row (or malformed) */

    /* ---- 4-wide gather loop ---- */
    movq    %r14, %r15
    andq    $-4, %r15               /* len4 = len & ~3 */
    addq    %rax, %r15              /* kend4 = k + len4 */
    cmpq    %r15, %rax
    jge     .Ltail

.Lvec_loop:
    /* load 4 column indices */
    movq    (%rcx,%rax,8), %rbx
    movq    8(%rcx,%rax,8), %rbp
    movq    16(%rcx,%rax,8), %r12
    movq    24(%rcx,%rax,8), %rsi

    /* gather x[col[..]] into ymm2 */
    vmovsd  (%r9,%rbx,8), %xmm2
    vmovhpd (%r9,%rbp,8), %xmm2, %xmm2
    vmovsd  (%r9,%r12,8), %xmm3
    vmovhpd (%r9,%rsi,8), %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm2

    /* multiply-accumulate with val[k..k+3] */
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lvec_loop

.Ltail:
    cmpq    %r13, %rax
    jge     .Lrow_reduce

.Ltail_loop:
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r9,%rbx,8), %xmm2
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Ltail_loop

.Lrow_reduce:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm2          /* [a0+a2, a1+a3] */
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)

    /* k continues from end of this row */
    movq    %r13, %rax

    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
