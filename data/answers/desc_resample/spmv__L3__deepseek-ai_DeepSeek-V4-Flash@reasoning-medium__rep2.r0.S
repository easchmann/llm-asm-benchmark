/* Sparse matrix-vector multiplication in CSR format (x86-64, AT&T syntax) */
    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load parameters into callee-saved/static registers */
    movq %rdi, %r12       /* nrows */
    movq %rdx, %r13       /* rowptr */
    movq %rcx, %r14       /* col */
    movq %r8, %rbx        /* val */
    movq %r9, %r15        /* x */

    /* The 7th argument (y) is on the stack: original rsp+8, after 6 pushes offset is 56 */
    movq 56(%rsp), %rbp   /* y */

    xorl %r10d, %r10d     /* i = 0 (row index) */

.Lrow_loop:
    cmpq %r12, %r10       /* i < nrows ? */
    jge .Ldone

    /* start = rowptr[i], end = rowptr[i+1] */
    movq (%r13,%r10,8), %r11        /* start */
    leaq 8(%r13,%r10,8), %rax       /* address of rowptr[i+1] */
    movq (%rax), %rax               /* end */

    xorpd %xmm0, %xmm0              /* sum = 0.0 */

    /* j = start */
    movq %r11, %rcx

.Lcol_loop:
    cmpq %rax, %rcx       /* j < end ? */
    jge .Lrow_done

    /* Load val[j] and x[col[j]] */
    movsd (%rbx,%rcx,8), %xmm1     /* val[j] */
    movq (%r14,%rcx,8), %rdx       /* idx = col[j] */
    movsd (%r15,%rdx,8), %xmm2     /* x[idx] */

    mulsd %xmm2, %xmm1             /* val[j] * x[col[j]] */
    addsd %xmm1, %xmm0             /* sum += product */

    incq %rcx                      /* ++j */
    jmp .Lcol_loop

.Lrow_done:
    movsd %xmm0, (%rbp,%r10,8)     /* y[i] = sum */
    incq %r10                      /* ++i */
    jmp .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
