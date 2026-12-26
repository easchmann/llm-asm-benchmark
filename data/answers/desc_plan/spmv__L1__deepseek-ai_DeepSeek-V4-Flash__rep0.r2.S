    .globl spmv
    .text

spmv:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* After 5 pushes, stack layout:
       return addr at 0(%rsp)
       saved r15 at 8(%rsp)
       saved r14 at 16(%rsp)
       saved r13 at 24(%rsp)
       saved r12 at 32(%rsp)
       saved rbx at 40(%rsp)
       y pointer at 48(%rsp) */

    /* Load y from stack into r8 */
    movq 48(%rsp), %r8          /* r8 = y */

    /* Move arguments to callee-saved registers */
    movq %rdx, %r12             /* r12 = rowptr */
    movq %rcx, %r13             /* r13 = col */
    movq %r8,  %r14             /* r14 = val (from original r8, which was val) */
    movq %r9,  %r15             /* r15 = x */
    
    /* Note: r8 was original val, but we already saved it to r14. 
       Now r8 still holds val (from caller), but we need y. 
       Reload y from stack */
    movq 48(%rsp), %r8          /* r8 = y (reload) */

    /* Initialize row index i = 0 */
    xorl %ebx, %ebx             /* rbx = 0 */

outer_loop:
    cmpq %rdi, %rbx
    jge done

    /* Load rowptr[i] and rowptr[i+1] */
    movq (%r12,%rbx,8), %r10    /* r10 = rowptr[i] */
    leaq 1(%rbx), %rax
    movq (%r12,%rax,8), %r11    /* r11 = rowptr[i+1] */

    /* Check empty row */
    cmpq %r10, %r11
    jne .Lrow_nonempty

    /* Empty row: store 0.0 */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8,%rbx,8)
    jmp .Lnext_row

.Lrow_nonempty:
    xorpd %xmm0, %xmm0
    movq %r10, %rax             /* k = start */

.Linner_loop:
    cmpq %rax, %r11
    jle .Lstore_row

    /* Load col[k] */
    movq (%r13,%rax,8), %rcx    /* rcx = col[k] */

    /* val[k] * x[col[k]] */
    movsd (%r14,%rax,8), %xmm1
    mulsd (%r15,%rcx,8), %xmm1
    addsd %xmm1, %xmm0

    incq %rax
    jmp .Linner_loop

.Lstore_row:
    movsd %xmm0, (%r8,%rbx,8)

.Lnext_row:
    incq %rbx
    jmp outer_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
