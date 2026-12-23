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
 * 8(%rsp) = y   (after prologue adjustments)
 */

spmv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* y pointer: 6 pushes * 8 = 48, plus return address 8 => 56(%rsp) */
    movq    56(%rsp), %r10          /* r10 = y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* r11 = i = 0 */
    movq    (%rdx), %rbx            /* rbx = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r12    /* r12 = rowptr[i+1] */
    movq    %rbx, %r13              /* r13 = k = rowptr[i] */
    movq    %r12, %rbx              /* next row's start */

    /* nnz = r12 - r13 */
    movq    %r12, %r14
    subq    %r13, %r14
    jle     .Lrow_empty

    /* pointers: col + 8*k , val + 8*k */
    leaq    (%rcx,%r13,8), %r15     /* colptr */
    leaq    (%r8,%r13,8), %rax      /* valptr */

    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator */

    cmpq    $4, %r14
    jl      .Ltail_check

    movq    %r14, %rbp
    andq    $-4, %rbp               /* number of vectorized elements */
    leaq    (%r15,%rbp,8), %r13     /* end of vector part for col */

.Lvec_loop:
    /* gather x[col[k..k+3]] */
    vmovdqu (%r15), %ymm2           /* 4 column indices (64-bit) */
    vmovupd (%rax), %ymm4           /* 4 values */
    vpcmpeqd %ymm3, %ymm3, %ymm3    /* all-ones mask */
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1

    addq    $32, %r15
    addq    $32, %rax
    cmpq    %r13, %r15
    jb      .Lvec_loop

    subq    %rbp, %r14              /* remaining elements */

.Ltail_check:
    testq   %r14, %r14
    jle     .Lreduce

.Ltail_loop:
    movq    (%r15), %r13
    vmovsd  (%r9,%r13,8), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r15
    addq    $8, %rax
    decq    %r14
    jnz     .Ltail_loop

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop
    jmp     .Lfinish

.Lrow_empty:
    movq    $0, (%r10,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Lfinish:
    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
