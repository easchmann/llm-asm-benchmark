/* 
 * Sparse Matrix-Vector Multiplication (CSR format)
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 * 
 * System V AMD64 ABI calling convention.
 * Uses AVX scalar double-precision instructions.
 */
.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Load 7th argument (y) from stack: 8(%rsp) holds y */
    movq    8(%rsp), %r10          # R10 = y (output vector pointer)

    /* Registers on entry:
     * RDI = nrows
     * RSI = ncols (unused)
     * RDX = rowptr
     * RCX = col
     * R8  = val
     * R9  = x
     * R10 = y (loaded above)
     */

.Louter_loop:
    testq   %rdi, %rdi             # Check nrows
    jz      .Ldone                 # If nrows == 0, exit (though nrows >= 1 per spec)

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %r11           # R11 = row_start = rowptr[i]
    movq    8(%rdx), %rax          # RAX = row_end   = rowptr[i+1]

    /* Initialize inner loop index k = row_start */
    movq    %r11, %rsi             # RSI = k

    /* Zero accumulator for y[i] */
    vxorpd  %xmm0, %xmm0, %xmm0    # XMM0 = 0.0

.Linner_loop:
    cmpq    %rax, %rsi             # Compare k with row_end
    jge     .Linner_done           # If k >= row_end, row is done

    /* Load col[k] */
    movq    (%rcx, %rsi, 8), %r11  # R11 = col[k]

    /* Load val[k] */
    vmovsd  (%r8, %rsi, 8), %xmm1  # XMM1 = val[k]

    /* Load x[col[k]] */
    vmovsd  (%r9, %r11, 8), %xmm2  # XMM2 = x[col[k]]

    /* Multiply val[k] * x[col[k]] */
    vmulsd  %xmm2, %xmm1, %xmm1    # XMM1 = val[k] * x[col[k]]

    /* Accumulate */
    vaddsd  %xmm1, %xmm0, %xmm0    # XMM0 += XMM1

    incq    %rsi                   # k++
    jmp     .Linner_loop

.Linner_done:
    /* Store result y[i] */
    vmovsd  %xmm0, (%r10)          # y[i] = accumulator

    /* Advance to next row */
    addq    $8, %r10               # y++
    addq    $8, %rdx               # rowptr++ (now points to rowptr[i+1])
    decq    %rdi                   # nrows--
    jmp     .Louter_loop

.Ldone:
    ret

.size spmv, .-spmv
