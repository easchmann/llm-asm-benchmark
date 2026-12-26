/* lu.S */
/* long lu(long n, double *A, long *ipiv) */

    .text
    .globl lu
lu:
    /* Callee-saved registers we'll use:
       RBX, RBP, R12, R13, R14, R15 */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* A pointer */
    movq    %rdx, %r14          /* ipiv pointer */

    /* Special case: if n == 0? But problem says n>=1, so skip.
       We'll keep n in r12. We'll use r15 as loop index k (0..n-1). */

    xorl    %r15d, %r15d        /* k = 0 */
    xorl    %ebx, %ebx          /* zero_return = 0 */

.Louter_loop:
    cmpq    %r12, %r15          /* if k >= n, done */
    jge     .Ldone

    /* Step 1: find pivot: max |A[i*n + k]| for i >= k */
    movq    %r15, %rbp          /* i = k, current best index */
    movq    %r15, %rax
    imulq   %r12, %rax          /* k*n */
    addq    %r15, %rax          /* k*n + k */
    leaq    (%r13,%rax,8), %rcx /* pointer to A[k][k] */
    movsd   (%rcx), %xmm0       /* candidate = A[k][k] */
    andpd   .Labs_mask(%rip), %xmm0 /* |value| */
    movq    %r15, %r9           /* best_idx = k */

    leaq    (%r15), %r10        /* i = k+1 */
    incq    %r10
    cmpq    %r12, %r10
    jge     .Lpivot_found

.Lpivot_loop:
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Lnext_pivot
    movapd  %xmm1, %xmm0
    movq    %r10, %r9
.Lnext_pivot:
    incq    %r10
    cmpq    %r12, %r10
    jl      .Lpivot_loop

.Lpivot_found:
    /* Store ipiv[k] = best_idx */
    movq    %r9, (%r14,%r15,8)

    /* Check if pivot is zero */
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm0      /* pivot value */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je      .Lzero_pivot

    /* If best_idx != k, swap rows k and best_idx */
    cmpq    %r15, %r9
    je      .Lno_swap

    /* swap row k and row best_idx */
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi   /* row k start */
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi   /* row best_idx start */
    movq    %r12, %rcx            /* column count */
.Lswap_loop:
    movsd   (%rdi), %xmm0
    movsd   (%rsi), %xmm1
    movsd   %xmm1, (%rdi)
    movsd   %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lswap_loop

.Lno_swap:

    /* Step 2: compute L and U for column k and rows > k */
    /* For i = k+1 .. n-1: factor = A[i][k] / pivot; store in A[i][k]; 
       then update row i: A[i][j] -= factor * A[k][j] for j=k+1..n-1 */

    movsd   (%rcx), %xmm0      /* pivot (after potential swap) */
    movq    %r15, %rbp          /* i = k+1 */
    incq    %rbp
    cmpq    %r12, %rbp
    jge     .Lcontinue_outer

.Lrow_loop:
    /* pointer to A[i][k] */
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm1      /* A[i][k] */
    divsd   %xmm0, %xmm1       /* factor */
    movsd   %xmm1, (%rdx)      /* store L */

    /* Update row i: for j = k+1 .. n-1 */
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rdi   /* row i start (at j=k) */
    addq    $8, %rdi              /* start at j=k+1 */
    /* row k start (at j=k+1) */
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rsi
    addq    $8, %rsi
    movq    %r12, %rcx
    subq    %r15, %rcx
    decq    %rcx                 /* number of columns to update = n-k-1 */
    cmpq    $0, %rcx
    jle     .Lnext_row

.Lupdate_loop:
    movsd   (%rdi), %xmm2
    movsd   (%rsi), %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lupdate_loop

.Lnext_row:
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Lrow_loop

.Lcontinue_outer:
    incq    %r15
    jmp     .Louter_loop

.Lzero_pivot:
    /* pivot is zero -> record first zero pivot, set return to k+1 */
    cmpq    $0, %rbx
    jne     .Lcontinue_zero
    leaq    1(%r15), %rbx       /* k+1 */
.Lcontinue_zero:
    incq    %r15
    jmp     .Louter_loop

.Ldone:
    movq    %rbx, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
