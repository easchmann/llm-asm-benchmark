/* x86-64 assembly implementation of trmv function
 * void trmv(long n, const double *L, const double *x, double *y)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of rows/cols)
 *   rsi = L (pointer to n x n matrix, row-major, lower triangle)
 *   rdx = x (pointer to input vector of size n)
 *   rcx = y (pointer to output vector of size n)
 */

.globl trmv
.type trmv, @function
trmv:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .Lend
    
    xor %r8, %r8            /* i = 0 (row counter) */
    
.Lrow_loop:
    cmp %r8, %rdi            /* if i >= n, we're done */
    jle .Lend
    
    /* For row i, compute y[i] = sum of L[i][j] * x[j] for j = 0 to i */
    /* Calculate offset to start of row i: i * n * 8 (8 bytes per double) */
    mov %r8, %r9
    imul %rdi, %r9           /* r9 = i * n */
    shl $3, %r9              /* r9 = i * n * 8 */
    
    xorpd %xmm0, %xmm0       /* accumulator = 0.0 */
    xor %r10, %r10           /* j = 0 (column counter) */
    
.Lcol_loop:
    cmp %r10, %r8            /* if j > i, exit inner loop */
    jl .Lcol_loop_end
    
    /* Load L[i][j] = L[i*n + j] */
    mov %r9, %r11
    add %r10, %r11
    shl $3, %r11             /* r11 = (i*n + j) * 8 */
    movsd (%rsi, %r11), %xmm1
    
    /* Load x[j] */
    mov %r10, %r11
    shl $3, %r11             /* r11 = j * 8 */
    movsd (%rdx, %r11), %xmm2
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .Lcol_loop
    
.Lcol_loop_end:
    /* Store y[i] = accumulator */
    mov %r8, %r11
    shl $3, %r11             /* r11 = i * 8 */
    movsd %xmm0, (%rcx, %r11)
    
    inc %r8
    jmp .Lrow_loop
    
.Lend:
    ret
