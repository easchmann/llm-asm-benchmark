    .text
    .globl  spmv
    .type   spmv, @function

/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 *   rdi = nrows
 *   rsi = ncols        (unused)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   16(%rbp) = y
 *
 * Register plan inside the row loop:
 *   rdx  rowptr      rcx  col        r8  val       r9  x
 *   r10  y           r11  i         rbx  running rowptr[i]
 *   r12  rowptr[i+1] r13  scratch (column index)
 *   r14  nnz in row / inner counter
 *   r15  &col[j]     rax  &val[j]    rsi  nrows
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
    movq    %rdi, %rsi              /* rsi = nrows (ncols not needed) */

    testq   %rsi, %rsi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %rbx            /* rbx = rowptr[0] */

    .p2align 4
.Lrow_loop:
    movq    8(%rdx,%r11,8), %r12    /* r12 = rowptr[i+1] */
    movq    %rbx, %r13              /* j = rowptr[i] */
    movq    %r12, %rbx              /* carry end -> next row's start */

    leaq    (%rcx,%r13,8), %r15     /* r15 = &col[j] */
    leaq    (%r8,%r13,8), %rax      /* rax = &val[j] */

    subq    %r13, %r12
    movq    %r12, %r14              /* r14 = nnz = rowptr[i+1]-rowptr[i] */

    vxorpd  %xmm1, %xmm1, %xmm1     /* scalar accumulator */

    cmpq    $4, %r14
    jb      .Ltail_check

    /* ---------- AVX2 gather loop: 4 nonzeros per iteration ---------- */
    vxorpd  %xmm4, %xmm4, %xmm4
    vmovapd %ymm4, %ymm6            /* ymm6 = acc0 = 0 */
    vmovapd %ymm4, %ymm7            /* ymm7 = acc1 = 0 */

    cmpq    $8, %r14
    jb      .Lvec4

    /* ---- unrolled by 8 (two gathers per iteration) ---- */
    .p2align 4
.Lvec8:
    vmovdqu (%r15), %ymm2           /* col[j..j+3]   */
    vmovdqu 32(%r15), %ymm8         /* col[j+4..j+7] */

    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %xmm3, %xmm3, %xmm3
    vgatherqpd %ymm5, (%r9,%ymm2,8), %ymm3

    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %xmm9, %xmm9, %xmm9
    vgatherqpd %ymm5, (%r9,%ymm8,8), %ymm9

    vmulpd  (%rax), %ymm3, %ymm3
    vmulpd  32(%rax), %ymm9, %ymm9
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm9, %ymm7, %ymm7

    addq    $64, %r15
    addq    $64, %rax
    subq    $8, %r14
    cmpq    $8, %r14
    jae     .Lvec8

    vaddpd  %ymm7, %ymm6, %ymm6

    cmpq    $4, %r14
    jb      .Lhsum

    .p2align 4
.Lvec4:
    vmovdqu (%r15), %ymm2
    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %xmm3, %xmm3, %xmm3
    vgatherqpd %ymm5, (%r9,%ymm2,8), %ymm3
    vmulpd  (%rax), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6

    addq    $32, %r15
    addq    $32, %rax
    subq    $4, %r14
    cmpq    $4, %r14
    jae     .Lvec4

.Lhsum:
    /* horizontal sum ymm6 -> xmm1 */
    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm1

.Ltail_check:
    testq   %r14, %r14
    jz      .Lstore

    /* ---------- scalar tail: 0..3 nonzeros ---------- */
    .p2align 4
.Lscalar_loop:
    movq    (%r15), %r13            /* c = col[j] */
    vmovsd  (%rax), %xmm2           /* v = val[j] */
    vmulsd  (%r9,%r13,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %r15
    addq    $8, %rax
    decq    %r14
    jnz     .Lscalar_loop

.Lstore:
    vmovsd  %xmm1, (%r10,%r11,8)    /* y[i] = sum */

    incq    %r11
    cmpq    %rsi, %r11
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
