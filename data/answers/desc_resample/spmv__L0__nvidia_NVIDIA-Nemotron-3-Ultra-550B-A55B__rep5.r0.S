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

    /* Move arguments to callee-saved registers */
    /* RDI: nrows, RSI: ncols, RDX: rowptr, RCX: col, R8: val, R9: x, [RSP+56]: y */
    movq    %rdi, %rbx        /* rbx = nrows */
    movq    %rdx, %rbp        /* rbp = rowptr */
    movq    %rcx, %r12        /* r12 = col */
    movq    %r8,  %r13        /* r13 = val */
    movq    %r9,  %r14        /* r14 = x */
    movq    56(%rsp), %r15    /* r15 = y (7th argument on stack) */

    /* Outer loop over rows: i in [0, nrows) */
    xorq    %rdi, %rdi        /* rdi = i = 0 */

.outer_loop:
    cmpq    %rbx, %rdi
    jge     .done             /* if i >= nrows, exit */

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rbp,%rdi,8), %rax       /* rax = rowptr[i] (start index k) */
    movq    8(%rbp,%rdi,8), %rcx      /* rcx = rowptr[i+1] (end index) */

    /* Check for empty row */
    cmpq    %rcx, %rax
    jge     .empty_row       /* if start >= end, row is empty */

    /* Inner loop: compute dot product for row i */
    xorpd   %xmm0, %xmm0     /* xmm0 = s = 0.0 */

    /* Calculate trip count for unrolling */
    movq    %rcx, %r8        /* r8 = end */
    subq    %rax, %r8        /* r8 = count = end - start */
    jbe     .remainder_loop  /* count <= 0 (should not happen due to check above) */

    /* Unroll by 4 */
    shrq    $2, %r8          /* r8 = count / 4 */
    jz      .remainder_loop  /* if count < 4, skip unrolled loop */

.unroll4_loop:
    /* Iteration k+0 */
    movq    (%r12,%rax,8), %rsi
    movsd   (%r13,%rax,8), %xmm1
    mulsd   (%r14,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    /* Iteration k+1 */
    movq    8(%r12,%rax,8), %rsi
    movsd   8(%r13,%rax,8), %xmm1
    mulsd   (%r14,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    /* Iteration k+2 */
    movq    16(%r12,%rax,8), %rsi
    movsd   16(%r13,%rax,8), %xmm1
    mulsd   (%r14,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    /* Iteration k+3 */
    movq    24(%r12,%rax,8), %rsi
    movsd   24(%r13,%rax,8), %xmm1
    mulsd   (%r14,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    addq    $4, %rax
    decq    %r8
    jnz     .unroll4_loop

.remainder_loop:
    cmpq    %rcx, %rax
    jge     .store_result

    movq    (%r12,%rax,8), %rsi
    movsd   (%r13,%rax,8), %xmm1
    mulsd   (%r14,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .remainder_loop

.empty_row:
    /* Zero accumulator for empty row */
    xorpd   %xmm0, %xmm0

.store_result:
    movsd   %xmm0, (%r15,%rdi,8)  /* y[i] = s */

    incq    %rdi
    jmp     .outer_loop

.done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.size spmv, .-spmv
