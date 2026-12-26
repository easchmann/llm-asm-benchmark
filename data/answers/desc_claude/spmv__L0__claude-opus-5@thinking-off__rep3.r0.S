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
 * 8(%rsp) = y   (at entry)
 */

spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %rax            /* k = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %rbx    /* end = rowptr[i+1] */

    /* s = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1     /* ymm0/ymm1 accumulators (vector part) */
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %rbx, %r12
    subq    %rax, %r12              /* count = end - k */
    jle     .Lrow_store_scalar_zero

    /* number of groups of 8 */
    movq    %r12, %r13
    sarq    $3, %r13
    testq   %r13, %r13
    jle     .Ltail_prep

    leaq    (%rax,%r13,8), %r14     /* k_vec_end = k + 8*groups */

.Lvec_loop:
    /* ---- first 4 ---- */
    movq    (%rcx,%rax,8), %r15
    vmovsd  (%r9,%r15,8), %xmm4
    movq    8(%rcx,%rax,8), %r15
    vmovhpd (%r9,%r15,8), %xmm4, %xmm4
    movq    16(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r15,8), %xmm5
    movq    24(%rcx,%rax,8), %r15
    vmovhpd (%r9,%r15,8), %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4

    vmovupd (%r8,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    /* ---- second 4 ---- */
    movq    32(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r15,8), %xmm4
    movq    40(%rcx,%rax,8), %r15
    vmovhpd (%r9,%r15,8), %xmm4, %xmm4
    movq    48(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r15,8), %xmm5
    movq    56(%rcx,%rax,8), %r15
    vmovhpd (%r9,%r15,8), %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4

    vmovupd 32(%r8,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    addq    $8, %rax
    cmpq    %r14, %rax
    jb      .Lvec_loop

.Ltail_prep:
    /* horizontal reduce ymm0 + ymm1 into xmm0 (scalar) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_loop:
    cmpq    %rbx, %rax
    jge     .Lrow_store
    movq    (%rcx,%rax,8), %r15
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%r9,%r15,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    jmp     .Ltail_loop

.Lrow_store_scalar_zero:
    /* empty row: xmm0 already zero; make sure k = end (k >= end already) */
    movq    %rbx, %rax

.Lrow_store:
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
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
