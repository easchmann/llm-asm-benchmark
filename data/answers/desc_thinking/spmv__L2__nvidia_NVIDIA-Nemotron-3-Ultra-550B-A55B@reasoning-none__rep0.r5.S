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
     *   y   = 16(%rbp)  (7th argument on stack)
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
    /* r8  = val (keep) */
    /* r9  = x (keep) */
    movq    16(%rbp), %r12      /* r12 = y                           */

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
     * Scalar dot-product using AVX scalar instructions (vmulsd, vaddsd)
     * ---------------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0 /* accumulator = 0                   */
    movq    %rdi, %rbx          /* k = row_start                     */

.L_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .L_row_store

    /* Load col[k] */
    movq    (%r15,%rbx,8), %rcx
    /* Load val[k] */
    vmovsd  (%r8,%rbx,8), %xmm1
    /* Load x[col[k]] and multiply: val * x[col] */
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm1
    /* Accumulate */
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rbx
    jmp     .L_scalar_loop

.L_row_store:
    vmovsd  %xmm0, (%r12,%rax,8)        /* y[i] = acc */
    jmp     .L_next_row

.L_empty_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)        /* y[i] = 0 */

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

