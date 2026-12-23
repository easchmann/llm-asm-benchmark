/* call-id: 427900 */
    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)

   rdi = nrows
   rsi = ncols        (unused)
   rdx = rowptr
   rcx = col
   r8  = val
   r9  = x
   16(%rbp) = y

   Register plan:
     r10 = y
     r11 = i (row index)
     rax = k   (current nonzero index)
     rsi = end (rowptr[i+1])
     ymm0..ymm3 = vector accumulators
     xmm4 = scalar accumulator
     ymm5 = gather mask (rebuilt each gather, since gather clobbers it)
*/

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    16(%rbp), %r10          /* r10 = y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %r11d, %r11d            /* i = 0 */
    movq    (%rdx), %rax            /* k = rowptr[0] */

    .p2align 4
.Lrow_loop:
    movq    8(%rdx,%r11,8), %rsi    /* end = rowptr[i+1] */

    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0     /* vector accumulator = 0 */

    movq    %rsi, %rbx
    subq    %rax, %rbx              /* nnz = end - k */
    jle     .Lrow_store             /* empty row -> y[i] = 0 */

    cmpq    $16, %rbx
    jl      .Lvec4_check

    /* ---- 16-wide main body: 4 accumulators of 4 doubles ---- */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %rsi, %r12
    subq    $16, %r12               /* loop while k <= end-16 */

    .p2align 4
.Lvec16_loop:
    /* --- block 0 --- */
    vmovdqu (%rcx,%rax,8), %ymm6            /* col[k..k+3] */
    vpcmpeqd %ymm5, %ymm5, %ymm5            /* full 256-bit all-ones mask */
    vxorpd  %xmm7, %xmm7, %xmm7
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm7  /* x[col[k..k+3]] */
    vmulpd  (%r8,%rax,8), %ymm7, %ymm7      /* * val[k..k+3] */
    vaddpd  %ymm7, %ymm0, %ymm0

    /* --- block 1 --- */
    vmovdqu 32(%rcx,%rax,8), %ymm6
    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %xmm8, %xmm8, %xmm8
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm8
    vmulpd  32(%r8,%rax,8), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1

    /* --- block 2 --- */
    vmovdqu 64(%rcx,%rax,8), %ymm6
    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %xmm9, %xmm9, %xmm9
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm9
    vmulpd  64(%r8,%rax,8), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm2, %ymm2

    /* --- block 3 --- */
    vmovdqu 96(%rcx,%rax,8), %ymm6
    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %xmm10, %xmm10, %xmm10
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm10
    vmulpd  96(%r8,%rax,8), %ymm10, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %r12, %rax
    jle     .Lvec16_loop

    /* combine the four accumulators into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lvec4_check:
    /* ---- 4-wide loop: while k <= end-4 ---- */
    movq    %rsi, %r12
    subq    $4, %r12
    cmpq    %r12, %rax
    jg      .Lvec_reduce

    .p2align 4
.Lvec4_loop:
    vmovdqu (%rcx,%rax,8), %ymm6
    vpcmpeqd %ymm5, %ymm5, %ymm5
    vxorpd  %xmm7, %xmm7, %xmm7
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm7
    vmulpd  (%r8,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %r12, %rax
    jle     .Lvec4_loop

.Lvec_reduce:
    /* horizontal sum of ymm0 into xmm4 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    /* ---- scalar remainder: while k < end ---- */
    cmpq    %rsi, %rax
    jge     .Lrow_store

    .p2align 4
.Lscalar_loop:
    movq    (%rcx,%rax,8), %r13     /* j = col[k] */
    vmovsd  (%r9,%r13,8), %xmm0     /* x[j] */
    vmulsd  (%r8,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm4, (%r10,%r11,8)    /* y[i] = acc */

    movq    %rsi, %rax              /* next row starts where this one ended */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
