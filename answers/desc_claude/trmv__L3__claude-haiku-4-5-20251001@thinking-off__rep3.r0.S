/* x86-64 assembly implementation of trmv function
 * void trmv(long n, const double *L, const double *x, double *y)
 * 
 * Arguments (System V calling convention):
 * rdi = n (number of rows/columns)
 * rsi = L (pointer to lower triangular matrix, row-major)
 * rdx = x (pointer to input vector)
 * rcx = y (pointer to output vector)
 */

.globl trmv
.type trmv, @function

trmv:
    /* rdi = n
     * rsi = L
     * rdx = x
     * rcx = y
     */
    
    cmp $0, %rdi        /* if n <= 0, exit */
    jle .done
    
    xor %r8, %r8        /* r8 = i (row counter) */
    
.row_loop:
    cmp %r8, %rdi       /* if i >= n, done */
    jle .done
    
    /* Compute y[i] = sum of L[i][j] * x[j] for j = 0 to i */
    vxorpd %xmm0, %xmm0, %xmm0  /* xmm0 = 0.0 (accumulator) */
    xor %r9, %r9        /* r9 = j (column counter) */
    
.col_loop:
    cmp %r8, %r9        /* if j > i, done with this row */
    jg .store_result
    
    /* Load L[i][j] = L[i*n + j] */
    mov %r8, %r10       /* r10 = i */
    imul %rdi, %r10     /* r10 = i*n */
    add %r9, %r10       /* r10 = i*n + j */
    movsd (%rsi,%r10,8), %xmm1  /* xmm1 = L[i*n + j] */
    
    /* Load x[j] */
    movsd (%rdx,%r9,8), %xmm2   /* xmm2 = x[j] */
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1         /* xmm1 = L[i][j] * x[j] */
    addsd %xmm1, %xmm0         /* xmm0 += xmm1 */
    
    inc %r9             /* j++ */
    jmp .col_loop
    
.store_result:
    /* Store y[i] = xmm0 */
    movsd %xmm0, (%rcx,%r8,8)   /* y[i] = accumulated sum */
    
    inc %r8             /* i++ */
    jmp .row_loop
    
.done:
    ret
