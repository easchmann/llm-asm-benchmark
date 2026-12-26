.section .text
.globl spmv
.type spmv, @function
.align 16

spmv:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers for preservation across loops */
    movq    %rdi, %rbx        /* nrows */
    movq    %rdx, %rbp        /* rowptr */
    movq    %rcx, %r12        /* col */
    movq    %r8,  %r13        /* val */
    movq    %r9,  %r14        /* x */
    movq    56(%rsp), %r15    /* y (7th argument, after 6 pushes = 48 bytes + 8 for return address) */

    /* Row index in %rsi (initially 0) */
    xorq    %rsi, %rsi

.Lrow_loop:
    cmpq    %rbx, %rsi
    jge     .Ldone

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rbp,%rsi,8), %rax        /* rowptr[i] */
    movq    8(%rbp,%rsi,8), %rdx       /* rowptr[i+1] */

    /* Initialize accumulator to 0 */
    xorpd   %xmm0, %xmm0

    /* Inner loop over nonzeros in this row */
    movq    %rax, %rdi                 /* j = start */
    cmpq    %rdx, %rdi
    jge     .Lstore_result

.Linner_loop:
    /* col[j] */
    movq    (%r12,%rdi,8), %r8
    /* val[j] */
    movsd   (%r13,%rdi,8), %xmm1
    /* x[col[j]] */
    movsd   (%r14,%r8,8), %xmm2
    /* multiply and accumulate */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdi
    cmpq    %rdx, %rdi
    jl      .Linner_loop

.Lstore_result:
    /* y[i] = sum */
    movsd   %xmm0, (%r15,%rsi,8)

    incq    %rsi
    jmp     .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
