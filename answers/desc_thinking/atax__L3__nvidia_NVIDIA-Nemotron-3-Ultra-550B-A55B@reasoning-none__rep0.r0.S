.text
.global atax
.type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * A is m x n row-major: A[i*n + j]
 * Computes y = A^T * (A * x)
 * Uses tmp (size m) as scratch space for intermediate result A*x
 */

.align 16
atax:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment:
     * rbx = m
     * r12 = n
     * r13 = A
     * r14 = x
     * r15 = y
     * rbp = tmp
     * r10 = n*8 (row stride in bytes)
     */
    movq    %rdi, %rbx        /* m */
    movq    %rsi, %r12        /* n */
    movq    %rdx, %r13        /* A */
    movq    %rcx, %r14        /* x */
    movq    %r8,  %r15        /* y */
    movq    %r9,  %rbp        /* tmp */

    /* Precompute row stride = n * 8 */
    leaq    (%r12,%r12,4), %r10   /* r10 = n*5 */
    salq    $1, %r10              /* r10 = n*10? Wait. Better: leaq (,%r12,8), %r10 */
    /* Actually: leaq (,%r12,8), %r10 */
    leaq    (,%r12,8), %r10       /* r10 = n * 8 (bytes per row) */

    /* ------------------------------------------------------------
     * Step 1: Compute tmp = A * x   (size m)
     * tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
     * ------------------------------------------------------------ */
    testq   %rbx, %rbx
    jle     .Lskip_ax        /* m <= 0 (should not happen per spec) */

    movq    %rbx, %rcx        /* rcx = m (outer loop counter) */
    movq    %r13, %rsi        /* rsi = row pointer (A) */
    movq    %rbp, %rdi        /* rdi = tmp pointer */

.Louter_ax:
    /* Initialize accumulator to zero */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Set up inner loop pointers */
    movq    %r14, %rdx        /* rdx = x pointer */
    movq    %rsi, %r8         /* r8 = A row element pointer */
    movq    %r12, %rax        /* rax = n */
    shrq    $2, %rax          /* rax = n/4 (number of 4-element vectors) */
    jz      .Lremainder_ax

.Linner_ax_vec:
    vmovupd (%rdx), %ymm1     /* load 4 x values */
    vmovupd (%r8), %ymm2      /* load 4 A values */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* acc += x * A */
    addq    $32, %rdx         /* x += 4 */
    addq    $32, %r8          /* A += 4 */
    decq    %rax
    jnz     .Linner_ax_vec

.Lremainder_ax:
    /* Handle remaining 0-3 elements */
    movq    %r12, %rax
    andq    $3, %rax          /* rax = n % 4 */
    jz      .Lreduce_store_ax

.Lscalar_rem_ax:
    vmovsd  (%rdx), %xmm1     /* load x[j] */
    vmovsd  (%r8), %xmm2      /* load A[i,j] */
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0   /* accumulate in low 64 bits of ymm0 */
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jnz     .Lscalar_rem_ax

.Lreduce_store_ax:
    /* Reduce ymm0 (4 partial sums) to scalar */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add: xmm0[0]+xmm0[1] -> xmm0[0] */
    vmovsd  %xmm0, (%rdi)           /* store to tmp[i] */

    /* Advance to next row */
    addq    %r10, %rsi        /* rsi += n*8 (next row) */
    addq    $8, %rdi          /* tmp++ */

    decq    %rcx
    jnz     .Louter_ax

.Lskip_ax:
    /* ------------------------------------------------------------
     * Step 2: Compute y = A^T * tmp   (size n)
     * y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
     * ------------------------------------------------------------ */
    /* Zero y array (n elements) */
    movq    %r12, %rcx        /* n */
    testq   %rcx, %rcx
    jle     .Ldone

    movq    %r15, %rdi        /* y pointer */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %rax
    shrq    $2, %rax          /* n/4 */
    jz      .Lzero_y_rem

.Lzero_y_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .Lzero_y_vec

.Lzero_y_rem:
    movq    %rcx, %rax
    andq    $3, %rax
    jz      .Laccumulate

.Lzero_y_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .Lzero_y_scalar

.Laccumulate:
    /* Accumulate: for each row i, y += tmp[i] * row_i */
    movq    %rbx, %rcx        /* m */
    movq    %r13, %rsi        /* A pointer (row 0) */
    movq    %rbp, %rdx        /* tmp pointer */

.Louter_at:
    vmovsd  (%rdx), %xmm0         /* load tmp[i] */
    vbroadcastsd %xmm0, %ymm0     /* broadcast to 4 doubles */
    addq    $8, %rdx              /* tmp++ */

    /* Inner loop over columns j */
    movq    %r12, %rax            /* n */
    shrq    $2, %rax              /* n/4 */
    movq    %rsi, %r8             /* r8 = current A row pointer */
    movq    %r15, %r9             /* r9 = y pointer */
    testq   %rax, %rax
    jz      .Lremainder_at

.Linner_at_vec:
    vmovupd (%r8), %ymm1          /* load 4 A values */
    vmovupd (%r9), %ymm2          /* load 4 y values */
    vfmadd231pd %ymm0, %ymm1, %ymm2   /* y += tmp[i] * A */
    vmovupd %ymm2, (%r9)          /* store y */
    addq    $32, %r8
    addq    $32, %r9
    decq    %rax
    jnz     .Linner_at_vec

.Lremainder_at:
    movq    %r12, %rax
    andq    $3, %rax
    jz      .Lnext_row_at

.Lscalar_rem_at:
    vmovsd  (%r8), %xmm1          /* A */
    vmovsd  (%r9), %xmm2          /* y */
    vmulsd  %xmm0, %xmm1, %xmm3   /* tmp[i] * A */
    vaddsd  %xmm3, %xmm2, %xmm2   /* y += ... */
    vmovsd  %xmm2, (%r9)          /* store */
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Lscalar_rem_at

.Lnext_row_at:
    addq    %r10, %rsi            /* next row: rsi += n*8 */
    decq    %rcx
    jnz     .Louter_at

.Ldone:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
