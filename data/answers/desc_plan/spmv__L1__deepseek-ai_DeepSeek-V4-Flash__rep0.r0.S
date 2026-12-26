    .globl spmv
    .text

spmv:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load y from stack: at 8(%rsp) after pushes */
    movq 8(%rsp), %r8

    /* Move arguments to callee-saved registers */
    movq %rdx, %r12          /* r12 = rowptr */
    movq %rcx, %r13          /* r13 = col */
    movq %r8, %r14           /* r14 = val  (NOTE: r8 was y, but we need val -> move first then reload y) */
    movq %r9, %r15           /* r15 = x */
    movq 8(%rsp), %r8        /* r8  = y (again, after using r8 for val) */

    /* Initialize row index i = 0 */
    xorl %ebx, %ebx          /* rbx = 0 */

outer_loop:
    /* if i >= nrows, exit */
    cmpq %rdi, %rbx
    jge done

    /* Load rowptr[i] and rowptr[i+1] */
    movq (%r12,%rbx,8), %r10    /* r10 = rowptr[i] */
    leaq 1(%rbx), %rax
    movq (%r12,%rax,8), %r11    /* r11 = rowptr[i+1] */

    /* Check empty row */
    cmpq %r10, %r11
    jne .Lrow_nonempty

    /* Empty row: store 0.0 to y[i] */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8,%rbx,8)
    jmp .Lnext_row

.Lrow_nonempty:
    /* Initialize accumulator xmm0 = 0.0 */
    xorpd %xmm0, %xmm0

    /* k = r10 */
    movq %r10, %rax

.Linner_loop:
    /* Compare k with end (r11) */
    cmpq %rax, %r11
    jle .Lstore_row

    /* Load col[k] */
    movq (%r13,%rax,8), %rcx   /* rcx = col[k] */

    /* Load val[k] */
    movsd (%r14,%rax,8), %xmm1

    /* Multiply by x[col[k]] */
    mulsd (%r15,%rcx,8), %xmm1

    /* Accumulate */
    addsd %xmm1, %xmm0

    /* k++ */
    incq %rax
    jmp .Linner_loop

.Lstore_row:
    /* Store result to y[i] */
    movsd %xmm0, (%r8,%rbx,8)

.Lnext_row:
    /* i++ */
    incq %rbx
    jmp outer_loop

done:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
