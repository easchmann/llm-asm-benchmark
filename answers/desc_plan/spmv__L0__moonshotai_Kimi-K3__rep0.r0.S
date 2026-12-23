/* spmv.S
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix-vector multiply:  y = A * x
 *
 * x86-64 Linux, System V AMD64 ABI, GNU as, AT&T syntax.
 * Uses AVX2 (4 doubles per vector iteration, gathered x elements).
 * Leaf function; calls nothing; saves only rbx.
 *
 * Register use after the prologue:
 *   rdi = nrows            rcx = col base      r9  = x base
 *   rdx = rowptr base      r8  = val base      rsi = y base
 *   rbx = i (row index)    r10 = k (nnz index, = rowptr[i] at row start)
 *   r11 = end (= rowptr[i+1]) for the current row
 *   rax = scratch          ymm5 = all-ones gather-mask constant
 *   ymm4 = 4 partial sums  xmm6 = scalar tail sum   others = scratch
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %rsi          /* y: 7th argument, fetched before any push */
    pushq   %rbx                   /* rbx is the only callee-saved reg we use */
    vpcmpeqd %ymm5, %ymm5, %ymm5   /* all-ones constant for the gather mask   */
    xorl    %ebx, %ebx             /* i = 0                                   */
    movq    (%rdx), %r10           /* k = rowptr[0] (not assumed to be 0)     */
    jmp     .Louter_test

.Louter_body:
    movq    8(%rdx,%rbx,8), %r11   /* end = rowptr[i+1]                       */
    vxorpd  %ymm4, %ymm4, %ymm4    /* 4 partial sums = 0.0                    */
    vxorpd  %xmm6, %xmm6, %xmm6    /* scalar tail sum = 0.0                   */

    /* vector loop: while (k + 4 <= end) process 4 nonzeros */
.Lvec_test:
    leaq    4(%r10), %rax
    cmpq    %rax, %r11
    jl      .Ltail_test            /* fewer than 4 elements left in this row  */
    vmovdqu (%rcx,%r10,8), %ymm1   /* col[k..k+3] (4 long indices)            */
    vmovdqa %ymm5, %ymm3           /* reload mask: gather zeroes it           */
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2  /* x[col[k..k+3]]             */
    vmovupd (%r8,%r10,8), %ymm0    /* val[k..k+3]                             */
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r10
    jmp     .Lvec_test

    /* scalar tail: while (k < end) process 1 nonzero */
.Ltail_test:
    cmpq    %r11, %r10
    jge     .Lreduce
    movq    (%rcx,%r10,8), %rax    /* col[k]                                  */
    vmovsd  (%r9,%rax,8), %xmm7    /* x[col[k]]                               */
    vmulsd  (%r8,%r10,8), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    incq    %r10
    jmp     .Ltail_test

    /* horizontal reduction of ymm4, add tail sum, store y[i] */
.Lreduce:
    vextractf128 $1, %ymm4, %xmm7  /* high two partial sums                   */
    vaddpd  %xmm7, %xmm4, %xmm4    /* two partial sums                        */
    vunpckhpd %xmm4, %xmm4, %xmm7  /* bring the second one down               */
    vaddsd  %xmm7, %xmm4, %xmm4    /* one double = row's vector part          */
    vaddsd  %xmm6, %xmm4, %xmm4    /* plus scalar tail sum                    */
    vmovsd  %xmm4, (%rsi,%rbx,8)   /* y[i] = s                                */
    incq    %rbx                   /* i++; k already equals rowptr[i+1]       */

.Louter_test:
    cmpq    %rdi, %rbx
    jl      .Louter_body

    popq    %rbx
    vzeroupper                     /* avoid AVX->SSE penalties for the caller */
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
