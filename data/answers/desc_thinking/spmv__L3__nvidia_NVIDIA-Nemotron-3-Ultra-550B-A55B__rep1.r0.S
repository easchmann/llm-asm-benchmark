.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument registers (System V AMD64):
     *   RDI = nrows
     *   RSI = ncols
     *   RDX = rowptr
     *   RCX = col
     *   R8  = val
     *   R9  = x
     *   [RSP+56] = y   (after 6 pushes, original RSP+8)
     */
    movq    %rdi, %r10          /* r10 = nrows (loop bound) */
    movq    %rdx, %rbp          /* rbp = rowptr base */
    movq    %rcx, %r12          /* r12 = col base */
    movq    %r8,  %r13          /* r13 = val base */
    movq    %r9,  %r14          /* r14 = x base */
    movq    56(%rsp), %r15      /* r15 = y base */

    xorq    %rbx, %rbx          /* rbx = row index i = 0 */

.outer_loop:
    cmpq    %r10, %rbx
    jge     .done               /* if i >= nrows, exit */

    /* Load row start and end indices from rowptr */
    movq    (%rbp,%rbx,8), %rsi     /* rsi = rowptr[i]   (start) */
    movq    8(%rbp,%rbx,8), %rdi    /* rdi = rowptr[i+1] (end)   */

    xorpd   %xmm0, %xmm0            /* accumulator = 0.0 */

    cmpq    %rdi, %rsi
    jge     .store_result           /* empty row */

.inner_loop:
    /* j = rsi, loop while j < end (rdi) */
    movq    (%r12,%rsi,8), %rdx     /* rdx = col[j] */
    movsd   (%r13,%rsi,8), %xmm1    /* xmm1 = val[j] */
    movsd   (%r14,%rdx,8), %xmm2    /* xmm2 = x[col[j]] */
    mulsd   %xmm2, %xmm1            /* xmm1 = val[j] * x[col[j]] */
    addsd   %xmm1, %xmm0            /* accumulator += ... */
    incq    %rsi
    cmpq    %rdi, %rsi
    jl      .inner_loop

.store_result:
    movsd   %xmm0, (%r15,%rbx,8)    /* y[i] = accumulator */
    incq    %rbx
    jmp     .outer_loop

.done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
