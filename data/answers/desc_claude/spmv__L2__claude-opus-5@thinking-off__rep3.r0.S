    .text
    .globl spmv
    .type spmv, @function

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
 * 8(%rsp) = y   (after no pushes)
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
    pushq   %r15

    xorq    %r11, %r11             /* row index i = 0 */
    movq    (%rdx), %rbx           /* rbx = rowptr[0] (start of current row) */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %rbp   /* rbp = rowptr[i+1] = end */

    movq    %rbx, %rax             /* k = start */
    vxorpd  %xmm0, %xmm0, %xmm0    /* acc0 */

    movq    %rbp, %r12
    subq    %rax, %r12             /* r12 = nnz in row */
    jle     .Lrow_store            /* empty row (or malformed) */

    /* ---- 4-wide gather-based main loop ---- */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    cmpq    $16, %r12
    jl      .Lscalar_head

    movq    %rbp, %r13
    subq    $16, %r13              /* r13 = end - 16 : last safe start for 16-block */

    /* use 256-bit accumulators */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

.Lblock16:
    /* load 16 column indices (4 x ymm of 4 longs) */
    vmovdqu (%rcx,%rax,8), %ymm8
    vmovdqu 32(%rcx,%rax,8), %ymm9
    vmovdqu 64(%rcx,%rax,8), %ymm10
    vmovdqu 96(%rcx,%rax,8), %ymm11

    /* gather x[col[..]] using 64-bit indices, scale 8 */
    vpcmpeqd %ymm15, %ymm15, %ymm15
    vmovapd  %ymm15, %ymm14
    vmovapd  %ymm15, %ymm13
    vmovapd  %ymm15, %ymm12

    vxorpd  %ymm0, %ymm0, %ymm0
    vgatherqpd %ymm15, (%r9,%ymm8,8), %ymm0

    vxorpd  %ymm1, %ymm1, %ymm1
    vgatherqpd %ymm14, (%r9,%ymm9,8), %ymm1

    vxorpd  %ymm2, %ymm2, %ymm2
    vgatherqpd %ymm13, (%r9,%ymm10,8), %ymm2

    vxorpd  %ymm3, %ymm3, %ymm3
    vgatherqpd %ymm12, (%r9,%ymm11,8), %ymm3

    vmovupd (%r8,%rax,8), %ymm8
    vmovupd 32(%r8,%rax,8), %ymm9
    vmovupd 64(%r8,%rax,8), %ymm10
    vmovupd 96(%r8,%rax,8), %ymm11

    vmulpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm1, %ymm1
    vmulpd  %ymm10, %ymm2, %ymm2
    vmulpd  %ymm11, %ymm3, %ymm3

    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm7, %ymm7

    addq    $16, %rax
    cmpq    %r13, %rax
    jle     .Lblock16

    /* reduce ymm4..ymm7 into xmm0 (scalar) */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm0
    jmp     .Lscalar_head2

.Lscalar_head:
    vxorpd  %xmm0, %xmm0, %xmm0

.Lscalar_head2:
    /* ---- scalar tail: k in [rax, rbp) ---- */
    cmpq    %rbp, %rax
    jge     .Lrow_store

.Lscalar_loop:
    movq    (%rcx,%rax,8), %r14
    vmovsd  (%r9,%r14,8), %xmm1
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbp, %rax
    jl      .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %rbp, %rbx             /* next row's start = this row's end */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
