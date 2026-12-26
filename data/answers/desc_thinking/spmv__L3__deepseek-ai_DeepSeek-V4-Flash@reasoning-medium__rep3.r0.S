/* spmv: CSR matrix-vector multiplication */
    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x */
    /* 7th argument y is at 8(%rsp) */
    mov 8(%rsp), %r10          /* r10 = y */

    /* Save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    xor %r12, %r12             /* i = 0 */
    test %rdi, %rdi            /* if (nrows <= 0) skip */
    jle .Ldone

.Louter:
    /* load rowptr[i] and rowptr[i+1] */
    mov (%rdx,%r12,8), %r13    /* start = rowptr[i] */
    mov 8(%rdx,%r12,8), %r14   /* end = rowptr[i+1] */

    xorpd %xmm0, %xmm0         /* sum = 0.0 */

    /* inner loop over nonzeros */
    mov %r13, %rbx             /* j = start */
    cmp %r14, %rbx
    jge .Lrow_done

.Linner:
    mov (%rcx,%rbx,8), %r15    /* col_index = col[j] */
    movsd (%r8,%rbx,8), %xmm1  /* val_temp = val[j] */
    mulsd (%r9,%r15,8), %xmm1  /* val_temp *= x[col_index] */
    addsd %xmm1, %xmm0         /* sum += val_temp */

    inc %rbx
    cmp %r14, %rbx
    jl .Linner

.Lrow_done:
    movsd %xmm0, (%r10,%r12,8) /* y[i] = sum */

    inc %r12
    cmp %rdi, %r12
    jl .Louter

.Ldone:
    /* restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
