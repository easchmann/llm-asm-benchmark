/* Sparse matrix-vector multiplication: y = A*x, A in CSR format. */
.text
.globl spmv
.type spmv, @function
spmv:
    /* Load y (7th argument) before pushing registers */
    movq 8(%rsp), %rax

    /* Preserve callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to safe registers */
    movq %rax, %r10          /* y = r10 */
    movq %rdi, %r12          /* nrows = r12 */
    movq %rdx, %r13          /* rowptr = r13 */
    movq %rcx, %r14          /* col = r14 */
    movq %r8, %r15           /* val = r15 */
    movq %r9, %r8            /* x = r8 */

    xorq %rbx, %rbx          /* row = 0 */
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Lend                /* if row >= nrows, exit */

    /* start = rowptr[row], end = rowptr[row+1] */
    movq (%r13,%rbx,8), %rcx
    movq 8(%r13,%rbx,8), %rdx

    xorpd %xmm0, %xmm0       /* sum = 0.0 */
    cmpq %rcx, %rdx
    je .Lrow_done            /* skip empty rows */

    /* inner loop over nonzeros: for (k=start; k<end; k++) */
    movq %rcx, %rdi          /* k = start */
.Lcol_loop:
    cmpq %rdx, %rdi
    jge .Lrow_done           /* if k >= end, done */

    movq (%r14,%rdi,8), %rax /* col[k] (long index) */
    movsd (%r15,%rdi,8), %xmm1 /* val[k] */
    mulsd (%r8,%rax,8), %xmm1 /* val[k] * x[col[k]] */
    addsd %xmm1, %xmm0       /* sum += product */
    incq %rdi
    jmp .Lcol_loop

.Lrow_done:
    movsd %xmm0, (%r10,%rbx,8) /* y[row] = sum */
    incq %rbx
    jmp .Lrow_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size spmv, .-spmv
