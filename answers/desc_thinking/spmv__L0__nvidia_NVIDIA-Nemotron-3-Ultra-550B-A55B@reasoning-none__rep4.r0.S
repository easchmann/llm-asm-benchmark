/*
 * spmv: Sparse Matrix-Vector Multiplication (CSR format)
 * 
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
 *           const double *val, const double *x, double *y)
 * 
 * System V AMD64 ABI calling convention:
 *   RDI = nrows
 *   RSI = ncols
 *   RDX = rowptr
 *   RCX = col
 *   R8  = val
 *   R9  = x
 *   [RSP+8] = y
 */

.section .text
.globl spmv
.type spmv, @function
.align 16

spmv:
    /* Function prologue */
    pushq %rbp
    movq %rsp, %rbp
    
    /* Save callee-saved registers we'll use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Load arguments into registers for easier access */
    movq %rdi, %r12        /* nrows */
    movq %rdx, %r13        /* rowptr */
    movq %rcx, %r14        /* col */
    movq %r8, %r15         /* val */
    movq %r9, %rbx         /* x */
    movq 16(%rbp), %r8     /* y (from stack) */
    
    /* Initialize loop counter for rows */
    xorq %rdi, %rdi        /* i = 0 */
    
    /* Check if nrows == 0 (though spec says nrows >= 1) */
    testq %r12, %r12
    je .L_done
    
.L_outer_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq (%r13,%rdi,8), %rax        /* rowptr[i] */
    movq 8(%r13,%rdi,8), %rdx       /* rowptr[i+1] */
    
    /* Check if row is empty */
    cmpq %rdx, %rax
    jge .L_row_empty
    
    /* Initialize sum to 0.0 */
    xorpd %xmm0, %xmm0
    
    /* Inner loop: iterate over non-zero elements in row i */
.L_inner_loop:
    /* Load column index and value */
    movq (%r14,%rax,8), %rcx        /* col[k] */
    movsd (%r15,%rax,8), %xmm1      /* val[k] */
    
    /* Load x[col[k]] */
    movsd (%rbx,%rcx,8), %xmm2
    
    /* Multiply and accumulate: s += val[k] * x[col[k]] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    /* Increment k */
    incq %rax
    
    /* Check if k < rowptr[i+1] */
    cmpq %rdx, %rax
    jl .L_inner_loop
    
    /* Store result in y[i] */
    movsd %xmm0, (%r8,%rdi,8)
    jmp .L_next_row
    
.L_row_empty:
    /* Empty row: store 0.0 */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8,%rdi,8)
    
.L_next_row:
    /* Increment row counter */
    incq %rdi
    
    /* Check if i < nrows */
    cmpq %r12, %rdi
    jl .L_outer_loop
    
.L_done:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    /* Function epilogue */
    popq %rbp
    ret

.size spmv, .-spmv
