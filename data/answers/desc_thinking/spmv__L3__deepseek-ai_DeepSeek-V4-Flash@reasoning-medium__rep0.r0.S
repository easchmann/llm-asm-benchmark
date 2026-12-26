/* spmv: CSR sparse matrix-vector multiplication
   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)
   System V AMD64 calling convention, AT&T syntax. */
    .text
    .globl  spmv
spmv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved / stable registers */
    movq    %rdi, %r12          /* nrows */
    movq    %rdx, %r13          /* rowptr */
    movq    %rcx, %r14          /* col */
    movq    %r8, %r15           /* val */
    movq    %r9, %rbx           /* x */
    movq    48(%rsp), %rsi      /* y (after 5 pushes, original +8 is at rsp+48) */

    xorq    %r10, %r10          /* i = 0 */

.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    /* start = rowptr[i], end = rowptr[i+1] */
    movq    (%r13,%r10,8), %rcx
    movq    8(%r13,%r10,8), %rdx

    /* if start == end -> row is empty, y[i] = 0 */
    cmpq    %rcx, %rdx
    je      .Lzero_row

    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0

    /* k = start */
    movq    %rcx, %rax

.Linner_loop:
    cmpq    %rdx, %rax
    jge     .Linner_done

    /* t = val[k] * x[col[k]] */
    movq    (%r14,%rax,8), %r8   /* col[k] */
    movsd   (%r15,%rax,8), %xmm1 /* val[k] */
    movsd   (%rbx,%r8,8), %xmm2  /* x[col[k]] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Linner_loop

.Linner_done:
    movsd   %xmm0, (%rsi,%r10,8)
    jmp     .Lnext_row

.Lzero_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rsi,%r10,8)

.Lnext_row:
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
