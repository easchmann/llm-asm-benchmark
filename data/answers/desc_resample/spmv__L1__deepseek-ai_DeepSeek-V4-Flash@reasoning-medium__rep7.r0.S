/* spmv.S */
    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Load y pointer from stack (7th argument) */
    movq    8(%rsp), %r10       /* r10 = y */

    /* Move arguments to safe registers */
    movq    %rdi, %r12           /* r12 = nrows */
    movq    %rdx, %r13           /* r13 = rowptr */
    movq    %rcx, %r14           /* r14 = col */
    movq    %r8,  %r15           /* r15 = val */
    movq    %r9,  %rbx           /* rbx = x */
    movq    %r10, %rbp           /* rbp = y */

    xorl    %r11d, %r11d         /* i = 0 */
.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    /* Load start = rowptr[i] and end = rowptr[i+1] */
    movq    (%r13,%r11,8), %rax  /* start */
    movq    8(%r13,%r11,8), %rcx /* end */

    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0

    /* k = start; if k >= end skip inner loop */
    movq    %rax, %rdx
    cmpq    %rcx, %rdx
    jge     .Lstore

.Linner_loop:
    /* Load col[k] into %rsi */
    movq    (%r14,%rdx,8), %rsi

    /* Load val[k] */
    movsd   (%r15,%rdx,8), %xmm1

    /* Load x[col[k]] */
    movsd   (%rbx,%rsi,8), %xmm2

    /* sum += val[k] * x[col[k]] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    cmpq    %rcx, %rdx
    jl      .Linner_loop

.Lstore:
    /* y[i] = sum */
    movsd   %xmm0, (%rbp,%r11,8)

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
