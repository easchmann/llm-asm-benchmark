    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows
 * rsi = ncols   (unused)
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

    movq    16(%rbp), %r10          /* y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %rbx            /* k = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r12    /* end = rowptr[i+1] */

    /* accumulators */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    movq    %r12, %r13
    subq    %rbx, %r13              /* n = end - k */
    jle     .Lrow_store

    /* ---- 8-wide gather loop ---- */
    movq    %r13, %r14
    sarq    $3, %r14                /* number of 8-blocks */
    testq   %r14, %r14
    jle     .Lafter8

    leaq    (%rcx,%rbx,8), %r15     /* &col[k] */
    leaq    (%r8,%rbx,8), %rax      /* &val[k] */

.Lloop8:
    vmovdqu (%r15), %ymm3           /* col[0..3] */
    vmovdqu 32(%r15), %ymm4         /* col[4..7] */
    vpcmpeqd %xmm7, %xmm7, %xmm7
    vpcmpeqd %xmm8, %xmm8, %xmm8
    vinsertf128 $1, %xmm7, %ymm7, %ymm7
    vinsertf128 $1, %xmm8, %ymm8, %ymm8
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vgatherqpd %ymm7, (%r9,%ymm3,8), %ymm5
    vgatherqpd %ymm8, (%r9,%ymm4,8), %ymm6
    vmovupd (%rax), %ymm3
    vmovupd 32(%rax), %ymm4
    vfmadd231pd %ymm3, %ymm5, %ymm1
    vfmadd231pd %ymm4, %ymm6, %ymm2
    addq    $64, %r15
    addq    $64, %rax
    decq    %r14
    jnz     .Lloop8

    movq    %r13, %r14
    andq    $-8, %r14
    addq    %r14, %rbx              /* k += 8*blocks */

.Lafter8:
    /* ---- scalar tail ---- */
    cmpq    %r12, %rbx
    jge     .Lreduce

.Ltail:
    movq    (%rcx,%rbx,8), %rax
    vmovsd  (%r9,%rax,8), %xmm3
    vfmadd231sd (%r8,%rbx,8), %xmm3, %xmm0
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Ltail

.Lreduce:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %r12, %rbx              /* k = end */
    incq    %r11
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
