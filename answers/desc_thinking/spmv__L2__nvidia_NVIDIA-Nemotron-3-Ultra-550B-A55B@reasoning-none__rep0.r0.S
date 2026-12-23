/* y = M x  --  sparse matrix-vector multiply (CSR format) */
/* x86-64, AT&T syntax, AVX2 (256-bit) + scalar fallback          */
/* System V AMD64 ABI */

.section .text
.global spmv
.type   spmv, @function

spmv:
    /* ------------------------------------------------------------
     * Register assignment (System V ABI):
     *   rdi = nrows
     *   rsi = ncols
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   y   = 8(%rsp)   (7th argument on stack)
     * ---------------------------------------------------------- */

    /* ---- Prologue ------------------------------------------------ */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---- Argument shuffle ---------------------------------------- */
    movq    %rdi, %r13          /* r13 = nrows                       */
    movq    %rdx, %r14          /* r14 = rowptr                      */
    movq    %rcx, %r15          /* r15 = col                         */
    movq    %r8,  %r8           /* r8  = val                         */
    movq    %r9,  %r9           /* r9  = x                           */
    movq    16(%rbp), %r12      /* r12 = y     (8(%rsp) before push) */

    /* ---- Outer loop over rows ------------------------------------ */
    xorq    %rax, %rax          /* row index i = 0                   */

.L_row_loop:
    cmpq    %r13, %rax
    jge     .L_done             /* if (i >= nrows) break;            */

    /* row_start = rowptr[i]  */
    movq    (%r14,%rax,8), %rdi
    /* row_end   = rowptr[i+1] */
    movq    8(%r14,%rax,8), %rsi

    /* nnz = row_end - row_start */
    movq    %rsi, %rdx
    subq    %rdi, %rdx
    testq   %rdx, %rdx
    jz      .L_empty_row        /* empty row -> y[i] = 0             */

    /* ------------------------------------------------------------
     * Vectorised dot-product (AVX2, 4 doubles per iter)
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0                   */
    movq    %rdi, %rbx          /* k = row_start                     */

.L_vec_loop:
    /* need at least 4 elements left? */
    leaq    4(%rbx), %rcx
    cmpq    %rsi, %rcx
    jg      .L_vec_done

    /* load 4 column indices */
    vmovdqu (%r15,%rbx,8), %ymm1        /* 4 x int64 */
    /* convert to 4 x int32 (indices fit in 32-bit for AVX2 gather) */
    vpmovq2d %ymm1, %ymm2
    /* gather 4 x double from x[col]  (scale = 8) */
    vpgatherdd %ymm2, (%r9), %ymm3      /* ymm3 = x[col[k..k+3]] */
    /* load 4 values */
    vmovupd (%r8,%rbx,8), %ymm4
    /* fmadd: acc += val * x[col] */
    vfmadd231pd %ymm4, %ymm3, %ymm0

    addq    $4, %rbx
    jmp     .L_vec_loop

.L_vec_done:
    /* horizontal add of ymm0 -> scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -8(%rbp)            /* spill to stack slot */

    /* ---- Scalar tail loop ---------------------------------------- */
    movsd   -8(%rbp), %xmm0            /* reload accumulator          */

.L_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .L_row_store

    movq    (%r15,%rbx,8), %rcx        /* col[k] */
    movsd   (%r8,%rbx,8), %xmm1        /* val[k] */
    mulsd   (%r9,%rcx,8), %xmm1        /* val * x[col] */
    addsd   %xmm1, %xmm0
    incq    %rbx
    jmp     .L_scalar_loop

.L_row_store:
    movsd   %xmm0, (%r12,%rax,8)       /* y[i] = acc */
    jmp     .L_next_row

.L_empty_row:
    movq    $0, (%r12,%rax,8)          /* y[i] = 0 */

.L_next_row:
    incq    %rax
    jmp     .L_row_loop

.L_done:
    /* ---- Epilogue ------------------------------------------------ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
