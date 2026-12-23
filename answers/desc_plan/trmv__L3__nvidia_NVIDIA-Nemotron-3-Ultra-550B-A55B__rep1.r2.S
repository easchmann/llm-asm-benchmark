.section .text
.globl trmv
.type trmv, @function
trmv:
    /*--------------------------------------------------------------
     * System V AMD64 calling convention:
     *   %rdi = n               (matrix dimension)
     *   %rsi = L               (base address of lower-triangular matrix, row-major)
     *   %rdx = x               (base address of input vector)
     *   %rcx = y               (base address of output vector)
     *--------------------------------------------------------------*/

    /* Precompute row stride in bytes: stride = n * 8 */
    movq    %rdi, %r8
    shlq    $3, %r8               /* %r8 = n * sizeof(double) */

    /* Initialize outer-loop index and row pointer */
    xorq    %r9, %r9              /* %r9 = i = 0 */
    movq    %rsi, %r10            /* %r10 = current_row = L */
    /* %rcx already holds y (output pointer), %rdx holds x */

outer_loop:
    /*--- Clear accumulators for this row --------------------------*/
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator (4 partial sums) */
    vxorpd  %xmm3, %xmm3, %xmm3   /* scalar accumulator */
    xorq    %r11, %r11            /* %r11 = j = 0 */

    /*--- Vectorised inner loop (4 elements per iteration) ---------
     * Only entered when at least 4 elements remain in the row,
     * i.e. when i >= 3 and j <= i-3.
     *--------------------------------------------------------------*/
    cmpq    $3, %r9
    jb      vector_done           /* if i < 3, skip vector loop */

    movq    %r9, %rax
    subq    $3, %rax              /* %rax = i - 3 (last valid start index for a 4-element chunk) */

vector_loop:
    cmpq    %rax, %r11
    ja      vector_done           /* exit if j > i-3 */

    vmovupd (%r10, %r11, 8), %ymm1   /* load 4 doubles from L[i, j:j+3] */
    vmovupd (%rdx, %r11, 8), %ymm2   /* load 4 doubles from x[j:j+3] */
    vmulpd  %ymm1, %ymm2, %ymm1      /* element-wise multiply */
    vaddpd  %ymm0, %ymm1, %ymm0      /* accumulate */
    addq    $4, %r11                 /* j += 4 */
    jmp     vector_loop

vector_done:
    /*--- Horizontal reduction of YMM0 into a scalar ----------------*/
    vextractf128 $1, %ymm0, %xmm4   /* high 128 bits */
    vaddpd       %xmm0, %xmm4, %xmm0    /* add low + high halves */
    vhaddpd      %xmm0, %xmm0, %xmm0    /* pairwise horizontal add */
    vhaddpd      %xmm0, %xmm0, %xmm0    /* final sum in low 64 bits of %xmm0 */
    vaddsd       %xmm3, %xmm0, %xmm3    /* add to scalar accumulator */

    /*--- Remainder loop (scalar) for the last 0-3 elements ---------*/
remainder_loop:
    cmpq    %r9, %r11
    ja      remainder_done          /* exit if j > i */

    vmovsd  (%r10, %r11, 8), %xmm4      /* load L[i,j] */
    vmovsd  (%rdx, %r11, 8), %xmm5      /* load x[j] */
    vmulsd  %xmm4, %xmm5, %xmm4         /* multiply */
    vaddsd  %xmm3, %xmm4, %xmm3         /* accumulate */
    incq    %r11
    jmp     remainder_loop

remainder_done:
    /*--- Store result ---------------------------------------------*/
    vmovsd  %xmm3, (%rcx)         /* y[i] = dot product */

    /*--- Advance to next row --------------------------------------*/
    addq    $8, %rcx              /* next output element */
    addq    %r8, %r10             /* next row of L (stride = n*8) */
    incq    %r9                   /* i++ */
    cmpq    %rdi, %r9
    jl      outer_loop            /* if i < n, continue */

    /*--- Clean up AVX upper state before returning ----------------*/
    vzeroupper
    ret

.size trmv, .-trmv
