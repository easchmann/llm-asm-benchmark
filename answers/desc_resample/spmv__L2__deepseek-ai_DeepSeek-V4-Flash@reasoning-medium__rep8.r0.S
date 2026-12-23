.globl spmv
.type spmv, @function
spmv:
    /* Load y pointer from stack (7th argument) */
    movq 8(%rsp), %r10

    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* i = 0 */
    xorl %r11d, %r11d
    /* rowptr pointer */
    movq %rdx, %r12

.L_row_loop:
    cmpq %rdi, %r11
    jge .L_done

    /* start = rowptr[i] */
    movq (%r12), %r13
    /* end = rowptr[i+1] */
    movq 8(%r12), %r14

    /* col_ptr = col + start*8 */
    leaq (%rcx,%r13,8), %r15
    /* val_ptr = val + start*8 */
    leaq (%r8,%r13,8), %rbx

    /* sum = 0.0 */
    xorpd %xmm0, %xmm0

.L_col_loop:
    cmpq %r14, %r13
    jge .L_col_done

    /* load col[j] and val[j] */
    movq (%r15), %rax
    movsd (%rbx), %xmm1

    /* load x[col[j]] */
    movsd (%r9,%rax,8), %xmm2

    /* sum += val[j] * x[col[j]] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    /* advance pointers */
    addq $8, %r15
    addq $8, %rbx
    incq %r13
    jmp .L_col_loop

.L_col_done:
    /* y[i] = sum */
    movsd %xmm0, (%r10,%r11,8)

    /* advance rowptr and i */
    addq $8, %r12
    incq %r11
    jmp .L_row_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size spmv, .-spmv
