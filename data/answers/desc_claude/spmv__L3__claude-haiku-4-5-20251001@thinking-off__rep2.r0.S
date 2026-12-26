/* x86-64 assembly implementation of sparse matrix-vector multiplication (SpMV)
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
 *           const double *val, const double *x, double *y)
 */

.globl spmv
.type spmv, @function

spmv:
    /* System V calling convention (x86-64 Linux):
     * rdi = nrows
     * rsi = ncols
     * rdx = rowptr
     * rcx = col
     * r8  = val
     * r9  = x
     * rsp+8 = y (on stack after return address)
     */
    
    push %rbx
    push %r12
    push %r13
    
    /* Get y pointer from stack */
    mov 32(%rsp), %r10      /* r10 = y */
    
    /* Handle edge case: nrows < 1 */
    cmp $0, %rdi
    jle .done
    
    /* r11 = row counter, starting at 0 */
    xor %r11, %r11
    
.row_loop:
    cmp %r11, %rdi
    jle .done
    
    /* Get row start and end indices from rowptr */
    mov (%rdx, %r11, 8), %r12    /* r12 = rowptr[row] */
    mov 8(%rdx, %r11, 8), %r13   /* r13 = rowptr[row+1] */
    
    /* Initialize accumulator for y[row] to 0.0 */
    xorpd %xmm0, %xmm0           /* xmm0 = 0.0 */
    
    /* Check if row is empty */
    cmp %r12, %r13
    jle .empty_row
    
.col_loop:
    cmp %r12, %r13
    jle .row_done
    
    /* Load column index */
    mov (%rcx, %r12, 8), %rbx    /* rbx = col[idx] */
    
    /* Load val[idx] and x[col[idx]] */
    movsd (%r8, %r12, 8), %xmm1  /* xmm1 = val[idx] */
    movsd (%r9, %rbx, 8), %xmm2  /* xmm2 = x[col[idx]] */
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1           /* xmm1 = val[idx] * x[col[idx]] */
    addsd %xmm1, %xmm0           /* xmm0 += xmm1 */
    
    /* Next nonzero in row */
    inc %r12
    jmp .col_loop
    
.empty_row:
    /* Row is empty, y[row] = 0.0 */
    
.row_done:
    /* Store result y[row] = accumulator */
    movsd %xmm0, (%r10, %r11, 8)
    
    /* Next row */
    inc %r11
    jmp .row_loop
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    ret
