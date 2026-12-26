/* cholesky: Cholesky decomposition of a symmetric positive definite matrix */
/* long cholesky(long n, double *A) */

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           /* align stack to 16 bytes */

    /* Arguments: rdi = n, rsi = A */
    movq    %rdi, %r15         /* r15 = n */
    movq    %rsi, %r14         /* r14 = A */
    
    /* Early exit if n == 0? Not needed per spec but safe */
    testq   %r15, %r15
    jz      .L_return_zero

    /* Outer loop over columns j = 0 .. n-1 */
    xorl    %r12d, %r12d       /* r12 = j (column index) */
.L_column_loop:
    cmpq    %r15, %r12
    jge     .L_return_zero

    /* Compute d = A[j*n + j] - sum_{k=0}^{j-1} A[j*n+k]^2 */
    movq    %r12, %rbx         /* rbx = j */
    imulq   %r15, %rbx         /* rbx = j*n */
    movsd   (%r14,%rbx,8), %xmm0   /* xmm0 = A[j*n + j] (lower part) */
    
    /* Check if j > 0 to compute sum */
    testq   %r12, %r12
    jz      .L_no_sum_diag
    
    /* Sum loop over k = 0 .. j-1 for diagonal */
    xorl    %r13d, %r13d       /* r13 = k */
    xorpd   %xmm2, %xmm2       /* xmm2 = sum accumulator */
    movq    %r12, %rcx         /* rcx = j (row index for A[j*n+k]) */
    imulq   %r15, %rcx         /* rcx = j*n */
.L_diag_sum_loop:
    movsd   (%r14,%rcx,8), %xmm1   /* xmm1 = A[j*n + k] */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm2
    incq    %r13
    incq    %rcx
    cmpq    %r12, %r13
    jl      .L_diag_sum_loop
    
    subsd   %xmm2, %xmm0       /* xmm0 = d */
    
.L_no_sum_diag:
    /* Check if d > 0, else return j+1 */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1       /* compare 0 > d? */
    jae     .L_return_j_plus_1 /* if d <= 0, return j+1 (using unsigned compare) */
    
    /* A[j][j] = sqrt(d) */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r14,%rbx,8)   /* A[j*n + j] = sqrt(d) */

    /* Inner loop over rows i = j+1 .. n-1 */
    movq    %r12, %rax         /* rax = j+1 */
    incq    %rax
    cmpq    %r15, %rax
    jge     .L_next_column
    
    movq    %r12, %rbx         /* rbx = j (for column offset) */
    imulq   %r15, %rbx         /* rbx = j*n */
    
    /* Loop over i = j+1 .. n-1 */
.L_row_loop:
    /* Compute A[i*n + j] - sum_{k=0}^{j-1} A[i*n+k] * A[j*n+k] */
    movq    %rax, %rcx         /* rcx = i */
    imulq   %r15, %rcx         /* rcx = i*n */
    movq    %rcx, %r13         /* save i*n */
    addq    %r12, %rcx         /* rcx = i*n + j */
    movsd   (%r14,%rcx,8), %xmm0   /* xmm0 = A[i*n + j] */
    
    /* Check if j > 0 */
    testq   %r12, %r12
    jz      .L_no_sum_row
    
    /* Sum loop over k = 0 .. j-1 */
    xorl    %r10d, %r10d       /* r10 = k */
    movq    %rbx, %r11         /* r11 = j*n (for A[j*n+k]) */
    movq    %r13, %r9          /* r9 = i*n (for A[i*n+k]) */
    xorpd   %xmm3, %xmm3       /* xmm3 = sum accumulator */
.L_row_sum_loop:
    movsd   (%r14,%r9,8), %xmm1   /* xmm1 = A[i*n + k] */
    movsd   (%r14,%r11,8), %xmm2   /* xmm2 = A[j*n + k] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3
    incq    %r10
    incq    %r9
    incq    %r11
    cmpq    %r12, %r10
    jl      .L_row_sum_loop
    
    subsd   %xmm3, %xmm0       /* numerator */
    
.L_no_sum_row:
    /* Divide by A[j*n + j] (already stored) */
    divsd   (%r14,%rbx,8), %xmm0
    movq    %r13, %rcx
    addq    %r12, %rcx
    movsd   %xmm0, (%r14,%rcx,8)   /* A[i*n + j] = result */
    
    incq    %rax                /* i++ */
    cmpq    %r15, %rax
    jl      .L_row_loop
    
.L_next_column:
    incq    %r12                /* j++ */
    jmp     .L_column_loop

.L_return_j_plus_1:
    movq    %r12, %rax
    incq    %rax
    jmp     .L_done

.L_return_zero:
    xorl    %eax, %eax

.L_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cholesky, .-cholesky
