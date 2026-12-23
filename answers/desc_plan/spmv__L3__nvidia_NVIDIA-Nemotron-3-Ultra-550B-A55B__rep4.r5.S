/*
 * Sparse matrix-vector multiplication (CSR format) using AVX2 gather.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 */
.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12

    /* Register mapping:
     * RDI = row index i (0..nrows-1)
     * R10 = nrows
     * RDX = rowptr
     * RCX = col
     * R8  = val
     * R9  = x
     * RBX = y (loaded from stack)
     * R12 = row_end (rowptr[i+1])
     * RAX = row_start (rowptr[i])
     * RSI = vector loop counter (count/4)
     * R11 = temporary (count, column index)
     * YMM0 = all-ones mask for gather (constant)
     * YMM1 = column indices (gather indices)
     * YMM2 = gather destination / mask (x values)
     * YMM3 = loaded val elements
     * YMM4 = vector accumulator (4 partial sums)
     * XMM5 = scalar accumulator for remainder
     */

    movq    %rdi, %r10          /* save nrows */
    xorq    %rdi, %rdi          /* i = 0 */
    movq    24(%rsp), %rbx      /* load y (7th argument) */

    /* Create all-ones mask in YMM0 for vgatherqpd */
    vpcmpeqq %ymm0, %ymm0, %ymm0

.Louter:
    cmpq    %r10, %rdi
    jge     .Lend               /* if i >= nrows, exit */

    /* Load row_start = rowptr[i], row_end = rowptr[i+1] */
    movq    (%rdx, %rdi, 8), %rax
    movq    8(%rdx, %rdi, 8), %r12
    movq    %r12, %r11
    subq    %rax, %r11          /* count = row_end - row_start */

    /* Initialize accumulators */
    vxorpd  %ymm4, %ymm4, %ymm4 /* vector accumulator = 0 */
    xorpd   %xmm5, %xmm5        /* scalar accumulator = 0 */

    /* Vectorised loop: process 4 elements per iteration */
    movq    %r11, %rsi
    shrq    $2, %rsi            /* count / 4 */
    testq   %rsi, %rsi
    jz      .Lscalar            /* skip if fewer than 4 elements */

.Lvec_loop:
    vmovdqu (%rcx, %rax, 8), %ymm1          /* load 4 column indices */
    vmovdqa %ymm0, %ymm2                    /* copy all-ones mask to gather dest/mask */
    vgatherqpd (%r9, %ymm1, 8), %ymm2, %ymm2 /* gather 4 x values using YMM2 as mask */
    vmovupd (%r8, %rax, 8), %ymm3           /* load 4 val elements */
    vmulpd  %ymm2, %ymm3, %ymm3             /* val * x */
    vaddpd  %ymm3, %ymm4, %ymm4             /* accumulate */
    addq    $4, %rax
    decq    %rsi
    jnz     .Lvec_loop

/* Scalar remainder loop (0-3 elements) */
.Lscalar:
    cmpq    %r12, %rax
    jge     .Lreduce          /* no remainder */

.Lscalar_loop:
    movq    (%rcx, %rax, 8), %r11        /* column index */
    movsd   (%r9, %r11, 8), %xmm0        /* x[col] */
    mulsd   (%r8, %rax, 8), %xmm0        /* * val */
    addsd   %xmm0, %xmm5                 /* scalar accumulate */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lscalar_loop

/* Horizontal reduction of vector accumulator + scalar remainder */
.Lreduce:
    vextractf128 $1, %ymm4, %xmm0        /* extract high 128 bits */
    vaddpd  %xmm0, %xmm4, %xmm4          /* add high to low */
    vhaddpd %xmm4, %xmm4, %xmm4          /* horizontal add -> low 64 bits = sum */
    vaddsd  %xmm5, %xmm4, %xmm4          /* add scalar remainder */

    /* Store result y[i] */
    vmovsd  %xmm4, (%rbx, %rdi, 8)

    incq    %rdi
    jmp     .Louter

.Lend:
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
