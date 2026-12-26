/* x86-64 assembly implementation of sparse matrix-vector multiplication (SpMV) */
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col, */
/*           const double *val, const double *x, double *y) */

.globl spmv
.type spmv, @function

spmv:
    /* System V AMD64 ABI calling convention:
       rdi = nrows
       rsi = ncols
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       rsp+8 = y (on stack after return address)
    */

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Load y pointer from stack argument */
    mov 16(%rbp), %r10      /* r10 = y */
    
    /* Handle nrows = 0 case */
    test %rdi, %rdi
    jz .Lend
    
    /* rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y */
    xor %r11, %r11         /* r11 = i (row counter) */
    
.Lrow_loop:
    cmp %r11, %rdi
    jle .Lend
    
    /* Load rowptr[i] and rowptr[i+1] */
    mov (%rdx, %r11, 8), %r12      /* r12 = rowptr[i] */
    mov 8(%rdx, %r11, 8), %r13     /* r13 = rowptr[i+1] */
    
    /* Initialize accumulator s = 0.0 */
    xorpd %xmm0, %xmm0
    
    /* Inner loop counter k */
    mov %r12, %r14                 /* r14 = k = rowptr[i] */
    
    /* Check if row is empty */
    cmp %r13, %r14
    jge .Lrow_done
    
.Linner_loop:
    cmp %r13, %r14
    jge .Lrow_done
    
    /* Load col[k] and val[k] */
    mov (%rcx, %r14, 8), %r15      /* r15 = col[k] (column index) */
    movsd (%r8, %r14, 8), %xmm1    /* xmm1 = val[k] */
    
    /* Load x[col[k]] */
    movsd (%r9, %r15, 8), %xmm2    /* xmm2 = x[col[k]] */
    
    /* Multiply and accumulate: s += val[k] * x[col[k]] */
    mulsd %xmm2, %xmm1             /* xmm1 = val[k] * x[col[k]] */
    addsd %xmm1, %xmm0             /* xmm0 = s += result */
    
    /* Increment k */
    inc %r14
    jmp .Linner_loop
    
.Lrow_done:
    /* Store y[i] = s */
    movsd %xmm0, (%r10, %r11, 8)
    
    /* Increment row counter */
    inc %r11
    jmp .Lrow_loop
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spmv, .-spmv
