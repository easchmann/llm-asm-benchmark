.section .text
.globl trmv
.type trmv, @function
trmv:
    /*--------------------------------------------------------------
     * System V AMD64 calling convention:
     *   RDI = n               (matrix dimension)
     *   RSI = L               (base address of lower-triangular matrix, row-major)
     *   RDX = x               (base address of input vector)
     *   RCX = y               (base address of output vector)
     *--------------------------------------------------------------*/

    /* Precompute row stride in bytes: stride = n * 8 */
    mov     r8, rdi
    shl     r8, 3               /* r8 = n * sizeof(double) */

    /* Initialize outer-loop index and row pointer */
    xor     r9, r9              /* r9 = i = 0 */
    mov     r10, rsi            /* r10 = current_row = L */
    /* rcx already holds y (output pointer), rdx holds x */

outer_loop:
    /*--- Clear accumulators for this row --------------------------*/
    vxorpd  ymm0, ymm0, ymm0    /* vector accumulator (4 partial sums) */
    vxorpd  xmm3, xmm3, xmm3    /* scalar accumulator */
    xor     r11, r11            /* r11 = j = 0 */

    /*--- Vectorised inner loop (4 elements per iteration) ---------
     * Only entered when at least 4 elements remain in the row,
     * i.e. when i >= 3 and j <= i-3.
     *--------------------------------------------------------------*/
    cmp     r9, 3
    jb      vector_done         /* if i < 3, skip vector loop */

    mov     rax, r9
    sub     rax, 3              /* rax = i - 3 (last valid start index for a 4-element chunk) */

vector_loop:
    cmp     r11, rax
    ja      vector_done         /* exit if j > i-3 */

    vmovupd ymm1, [r10 + r11*8] /* load 4 doubles from L[i, j:j+3] */
    vmovupd ymm2, [rdx + r11*8] /* load 4 doubles from x[j:j+3] */
    vmulpd  ymm1, ymm1, ymm2    /* element-wise multiply */
    vaddpd  ymm0, ymm0, ymm1    /* accumulate */
    add     r11, 4              /* j += 4 */
    jmp     vector_loop

vector_done:
    /*--- Horizontal reduction of YMM0 into a scalar ----------------*/
    vextractf128 xmm4, ymm0, 1  /* high 128 bits */
    vaddpd       xmm0, xmm0, xmm4   /* add low + high halves */
    vhaddpd      xmm0, xmm0, xmm0   /* pairwise horizontal add -> total sum in low 64 bits */
    vaddsd       xmm3, xmm3, xmm0   /* add to scalar accumulator */

    /*--- Remainder loop (scalar) for the last 0-3 elements ---------*/
remainder_loop:
    cmp     r11, r9
    ja      remainder_done      /* exit if j > i */

    vmovsd  xmm4, [r10 + r11*8]     /* load L[i,j] */
    vmulsd  xmm4, xmm4, [rdx + r11*8] /* multiply by x[j] */
    vaddsd  xmm3, xmm3, xmm4        /* accumulate */
    inc     r11
    jmp     remainder_loop

remainder_done:
    /*--- Store result ---------------------------------------------*/
    vmovsd  [rcx], xmm3         /* y[i] = dot product */

    /*--- Advance to next row --------------------------------------*/
    add     rcx, 8              /* next output element */
    add     r10, r8             /* next row of L (stride = n*8) */
    inc     r9                  /* i++ */
    cmp     r9, rdi
    jb      outer_loop          /* if i < n, continue */

    /*--- Clean up AVX upper state before returning ----------------*/
    vzeroupper
    ret

.size trmv, .-trmv
