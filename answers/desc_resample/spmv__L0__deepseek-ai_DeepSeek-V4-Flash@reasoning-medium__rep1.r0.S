/* spmv: y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]] */
/* System V x86-64, AT&T syntax */

.text
.globl spmv
.type spmv, @function

spmv:
    pushq %rbp
    movq %rsp, %rbp

    /* Save callee-saved registers we use (r12, r13) */
    pushq %r12
    pushq %r13

    /* r10 = y */
    movq 16(%rbp), %r10

    /* r11 = nrows */
    movq %rdi, %r11

    /* rdi = i (row index) = 0 */
    xorq %rdi, %rdi

.Louter:
    /* while (i < nrows) */
    cmpq %r11, %rdi
    jge .Ldone

    /* Compute start = rowptr[i], end = rowptr[i+1] */
    movq (%rdx, %rdi, 8), %rax   /* start */
    movq 8(%rdx, %rdi, 8), %rsi  /* end */

    /* k = r12 = start, limit = r13 = end */
    movq %rax, %r12
    movq %rsi, %r13

    /* accumulator = 0.0 */
    xorpd %xmm0, %xmm0

    /* if start < end, run the inner loop */
    cmpq %r13, %r12
    jge .Lstore

.Linner:
    /* while (k < end) */
    cmpq %r13, %r12
    jge .Lstore

    /* load col[k] */
    movq (%rcx, %r12, 8), %rax
    /* load val[k] */
    movsd (%r8, %r12, 8), %xmm1
    /* load x[col[k]] */
    movsd (%r9, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r12
    jmp .Linner

.Lstore:
    /* y[i] = accumulator */
    movsd %xmm0, (%r10, %rdi, 8)

    incq %rdi
    jmp .Louter

.Ldone:
    /* restore saved registers */
    popq %r13
    popq %r12
    popq %rbp
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
