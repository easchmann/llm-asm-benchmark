/* x86-64 assembly implementation of trmv: y = L * x
 * where L is a lower triangular n x n matrix stored row-major,
 * x and y are vectors of length n.
 *
 * Arguments (System V AMD64 ABI):
 * rdi = n (number of rows/cols)
 * rsi = L (pointer to matrix, row-major)
 * rdx = x (pointer to vector x)
 * rcx = y (pointer to vector y, output)
 */

.text
.globl trmv
.type trmv, @function

trmv:
    /* Compute y = L * x for lower triangular matrix L
     * y[i] = sum(L[i,j] * x[j]) for j = 0..i
     */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    /* rdi = n
     * rsi = L
     * rdx = x
     * rcx = y
     */
    
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = L */
    mov %rdx, %r14          /* r14 = x */
    mov %rcx, %rbx          /* rbx = y */
    
    test %r12, %r12
    jz .done
    
    xor %r8, %r8            /* r8 = i (row index) */
    
.row_loop:
    cmp %r8, %r12
    jle .done
    
    /* Process row i
     * y[i] = sum(L[i,j] * x[j]) for j = 0..i
     */
    
    xorpd %xmm0, %xmm0      /* xmm0 = 0.0 (accumulator) */
    xor %r9, %r9            /* r9 = j (column index) */
    
.col_loop:
    cmp %r9, %r8
    jl .col_done
    
    /* Load L[i,j] and x[j], multiply and accumulate
     * L[i,j] is at address: L + (i*n + j)*8
     * x[j] is at address: x + j*8
     */
    
    mov %r8, %rax
    imul %r12, %rax         /* rax = i * n */
    add %r9, %rax           /* rax = i*n + j */
    movsd (%r13,%rax,8), %xmm1   /* xmm1 = L[i,j] */
    movsd (%r14,%r9,8), %xmm2    /* xmm2 = x[j] */
    mulsd %xmm2, %xmm1      /* xmm1 = L[i,j] * x[j] */
    addsd %xmm1, %xmm0      /* xmm0 += L[i,j] * x[j] */
    
    inc %r9
    jmp .col_loop
    
.col_done:
    /* Store y[i] = xmm0 */
    movsd %xmm0, (%rbx,%r8,8)
    
    inc %r8
    jmp .row_loop
    
.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
