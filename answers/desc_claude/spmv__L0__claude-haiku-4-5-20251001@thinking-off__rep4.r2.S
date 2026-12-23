.globl spmv
.text

/*
 * spmv - Sparse matrix-vector multiplication in CSR format
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = nrows (long)
 *   rsi = ncols (long)
 *   rdx = rowptr (const long *)
 *   rcx = col (const long *)
 *   r8  = val (const double *)
 *   r9  = x (const double *)
 *   [rsp+8] = y (double *)  [at entry, before any pushes]
 */

spmv:
    /* Save y pointer from stack before modifying rsp */
    mov 8(%rsp), %r10        /* r10 = y */
    
    push %rbp
    mov %rsp, %rbp
    
    /* Save callee-saved registers we'll use */
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r11           /* r11 = nrows */
    
    xor %r12, %r12           /* r12 = i (row index) */
    
    /* Check if nrows <= 0 */
    test %r11, %r11
    jle .done
    
.row_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    mov (%rdx, %r12, 8), %r13      /* r13 = rowptr[i] */
    mov 8(%rdx, %r12, 8), %r14     /* r14 = rowptr[i+1] */
    
    /* Initialize sum to 0.0 */
    xorpd %xmm0, %xmm0
    
    /* Check if row is empty */
    cmp %r13, %r14
    jle .empty_row
    
    /* k = rowptr[i] */
    mov %r13, %r15
    
.col_loop:
    /* Check if k < rowptr[i+1] */
    cmp %r14, %r15
    jge .row_done
    
    /* Load col[k] */
    mov (%rcx, %r15, 8), %rax     /* rax = col[k] */
    
    /* Load val[k] into xmm1 */
    movsd (%r8, %r15, 8), %xmm1   /* xmm1 = val[k] */
    
    /* Load x[col[k]] into xmm2 */
    movsd (%r9, %rax, 8), %xmm2   /* xmm2 = x[col[k]] */
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1            /* xmm1 = val[k] * x[col[k]] */
    addsd %xmm1, %xmm0            /* xmm0 += result */
    
    /* k++ */
    inc %r15
    jmp .col_loop
    
.row_done:
.empty_row:
    /* Store y[i] = s */
    movsd %xmm0, (%r10, %r12, 8)
    
    /* i++ */
    inc %r12
    
    /* Check if i < nrows */
    cmp %r11, %r12
    jl .row_loop
    
.done:
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
