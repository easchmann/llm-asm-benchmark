    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *   rdi = nrows
 *   rsi = ncols
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y
 */
spmv:
    movq    8(%rsp), %r10          /* r10 = y */
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    xorq    %r11, %r11             /* r11 = i = 0 */
    movq    (%rdx), %rbx           /* rbx = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %rbp   /* rbp = rowptr[i+1] = end */
    movq    %rbx, %r12             /* r12 = k = rowptr[i] */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %rbp, %r13
    subq    %r12, %r13             /* r13 = count */
    jle     .Lrow_store            /* empty row (or malformed) */

    cmpq    $4, %r13
    jl      .Ltail_setup

    /* r14 = last index for which a full 4-wide block fits */
    movq    %rbp, %r14
    subq    $4, %r14               /* k <= r14 allows block of 4 */

.Lvec_loop:
    /* load 4 column indices (64-bit) */
    vmovdqu (%rcx,%r12,8), %ymm2        /* ymm2 = col[k..k+3] */
    /* gather x[col[k..k+3]] with 64-bit indices, scale 8 */
    vpcmpeqd %xmm3, %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3 /* ymm3 = all ones mask */
    vxorpd  %ymm4, %ymm4, %ymm4
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4
    vmovupd (%r8,%r12,8), %ymm5         /* val[k..k+3] */
    vfmadd231pd %ymm4, %ymm5, %ymm1

    addq    $4, %r12
    cmpq    %r14, %r12
    jle     .Lvec_loop

.Ltail_setup:
    cmpq    %rbp, %r12
    jge     .Lreduce

.Ltail_loop:
    movq    (%rcx,%r12,8), %r13         /* col[k] */
    vmovsd  (%r8,%r12,8), %xmm6         /* val[k] */
    vmulsd  (%r9,%r13,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    addq    $1, %r12
    cmpq    %rbp, %r12
    jl      .Ltail_loop

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %rbp, %rbx                  /* next row start = this row end */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
