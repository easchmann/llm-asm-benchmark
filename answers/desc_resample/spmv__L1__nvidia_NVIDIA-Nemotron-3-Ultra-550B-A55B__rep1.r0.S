.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument assignment (System V AMD64 ABI) */
    /* RDI = nrows, RSI = ncols, RDX = rowptr, RCX = col */
    /* R8  = val,     R9  = x,      [RSP+48] = y (after 5 pushes) */

    movq    %rdi, %rbx            /* %rbx = nrows (loop counter) */
    movq    %rdx, %r12            /* %r12 = rowptr base */
    movq    %rcx, %r13            /* %r13 = col base */
    movq    %r8,  %r14            /* %r14 = val base */
    movq    %r9,  %r15            /* %r15 = x base */
    movq    48(%rsp), %rdi        /* %rdi = y pointer (volatile) */

    /* Main loop over rows */
.row_loop:
    testq   %rbx, %rbx
    jz      .epilog

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r12), %rax          /* %rax = rowptr[i] (start index) */
    movq    8(%r12), %rcx         /* %rcx = rowptr[i+1] (end index) */
    addq    $8, %r12              /* advance rowptr for next row */

    /* Compute nonzero count for this row */
    subq    %rax, %rcx            /* %rcx = count */
    xorpd   %xmm0, %xmm0          /* sum0 = 0.0 */
    xorpd   %xmm1, %xmm1          /* sum1 = 0.0 */
    jz      .finish_row           /* empty row */

    /* Inner loop: process two elements per iteration (unrolled) */
    movq    %rax, %rsi            /* %rsi = k (index into val/col) */
    subq    $2, %rcx              /* decrement count by 2 for loop condition */
    jl      .remainder            /* count < 2 */

.inner_loop_2:
    /* First element */
    movq    (%r13,%rsi,8), %rdx   /* %rdx = col[k] */
    vmovsd  (%r15,%rdx,8), %xmm2  /* %xmm2 = x[col[k]] */
    vfmadd231sd (%r14,%rsi,8), %xmm2, %xmm0  /* sum0 += x * val[k] */

    /* Second element */
    movq    8(%r13,%rsi,8), %rdx  /* %rdx = col[k+1] */
    vmovsd  (%r15,%rdx,8), %xmm2  /* %xmm2 = x[col[k+1]] */
    vfmadd231sd 8(%r14,%rsi,8), %xmm2, %xmm1 /* sum1 += x * val[k+1] */

    addq    $2, %rsi              /* k += 2 */
    subq    $2, %rcx              /* count -= 2 */
    jge     .inner_loop_2

.remainder:
    addq    $2, %rcx              /* restore remaining count (0 or 1) */
    jz      .finish_row           /* no remainder */

    /* Process last element (count == 1) */
    movq    (%r13,%rsi,8), %rdx
    vmovsd  (%r15,%rdx,8), %xmm2
    vfmadd231sd (%r14,%rsi,8), %xmm2, %xmm0

.finish_row:
    vaddsd  %xmm1, %xmm0, %xmm0   /* combine partial sums */
    vmovsd  %xmm0, (%rdi)         /* y[i] = sum */
    addq    $8, %rdi              /* advance y pointer */

    decq    %rbx
    jnz     .row_loop

.epilog:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
