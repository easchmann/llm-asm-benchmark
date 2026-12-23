/*
 * Sparse matrix-vector multiplication (CSR format)
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI calling convention.
 * Uses VEX-encoded scalar double instructions (AVX).
 */
    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Load 7th argument (y) from stack */
    mov     8(%rsp), %r10          # y pointer

    /* Check if nrows == 0 */
    test    %rdi, %rdi
    jz      .Ldone

.Louter:
    /* rowptr[i] and rowptr[i+1] */
    mov     (%rdx), %rax           # k = rowptr[i]
    mov     8(%rdx), %rsi          # end = rowptr[i+1]

    /* Initialize sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Skip inner loop if row is empty (k >= end) */
    cmp     %rax, %rsi
    jae     .Lstore

.Linner:
    /* Load column index */
    mov     (%rcx, %rax, 8), %r11  # col[k]

    /* Load val[k] and x[col[k]], multiply, accumulate */
    vmovsd  (%r8, %rax, 8), %xmm1  # val[k]
    vmovsd  (%r9, %r11, 8), %xmm2  # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1    # val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    # sum += product

    /* Next nonzero */
    inc     %rax
    cmp     %rax, %rsi
    ja      .Linner                # jump if k < end (unsigned)

.Lstore:
    /* Store result y[i] = sum */
    vmovsd  %xmm0, (%r10)

    /* Advance to next row */
    add     $8, %rdx
    add     $8, %r10
    dec     %rdi
    jnz     .Louter

.Ldone:
    ret

    .size spmv, .-spmv
