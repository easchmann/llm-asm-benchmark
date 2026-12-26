.globl trmv

/* 
 * void trmv(long n, const double *L, const double *x, double *y)
 * 
 * Arguments (System V calling convention):
 *   rdi = n (number of rows/columns)
 *   rsi = L (pointer to n x n matrix, row-major, lower triangular)
 *   rdx = x (pointer to input vector of length n)
 *   rcx = y (pointer to output vector of length n)
 *
 * Computes: y = L * x where L is lower triangular
 *
 * Algorithm:
 *   For each row i from 0 to n-1:
 *     y[i] = sum of L[i,j] * x[j] for j from 0 to i (inclusive, since L is lower triangular)
 */

trmv:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .Ldone
    
    /* 
     * rdi = n
     * rsi = L
     * rdx = x
     * rcx = y
     * 
     * We'll use:
     *   r8 = loop counter i (current row)
     *   r9 = inner loop counter j
     *   r10 = pointer to current row in L (L + i*n*8)
     *   xmm0 = accumulator for dot product
     */
    
    xor %r8, %r8            /* i = 0 */
    
.Lrow_loop:
    cmp %r8, %rdi           /* if i >= n, done */
    jle .Ldone
    
    /* Clear accumulator for this row's dot product */
    xorpd %xmm0, %xmm0      /* y[i] accumulator = 0.0 */
    
    /* Calculate pointer to start of row i in L: L + i*n*8 */
    mov %r8, %r10
    imul %rdi, %r10         /* r10 = i * n */
    shl $3, %r10            /* r10 = i * n * 8 (convert to bytes) */
    add %rsi, %r10          /* r10 = L + i*n*8 (pointer to L[i,0]) */
    
    xor %r9, %r9            /* j = 0 */
    
.Linner_loop:
    cmp %r9, %r8            /* if j > i, exit inner loop */
    jl .Linner_done
    
    /* Load L[i,j] from L[i*n + j] */
    mov %r9, %r11
    shl $3, %r11            /* r11 = j * 8 */
    movsd (%r10, %r11), %xmm1  /* xmm1 = L[i,j] */
    
    /* Load x[j] */
    mov %r9, %r11
    shl $3, %r11            /* r11 = j * 8 */
    movsd (%rdx, %r11), %xmm2  /* xmm2 = x[j] */
    
    /* Multiply and accumulate: y[i] += L[i,j] * x[j] */
    mulsd %xmm2, %xmm1      /* xmm1 = L[i,j] * x[j] */
    addsd %xmm1, %xmm0      /* xmm0 += result */
    
    inc %r9                 /* j++ */
    jmp .Linner_loop
    
.Linner_done:
    /* Store y[i] = xmm0 */
    mov %r8, %r11
    shl $3, %r11            /* r11 = i * 8 */
    movsd %xmm0, (%rcx, %r11)  /* y[i] = xmm0 */
    
    inc %r8                 /* i++ */
    jmp .Lrow_loop
    
.Ldone:
    ret
