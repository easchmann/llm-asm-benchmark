/* cholesky.S - x86-64 implementation of Cholesky decomposition */
/* 
   long cholesky(long n, double *A)
   A is n x n matrix stored row-major
   Returns 0 on success, or j+1 if matrix is not positive definite
*/

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Set up frame pointer */
    movq %rsp, %rbp
    
    /* Save arguments */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* A */
    
    /* Check if n == 0 */
    testq %r12, %r12
    jz .Lreturn_zero
    
    /* Outer loop: for j = 0 to n-1 */
    xorq %r14, %r14          /* j = 0 */
.Louter_loop:
    cmpq %r12, %r14          /* if j >= n, done */
    jge .Lreturn_zero
    
    /* Compute A[j][j] - sum_{k=0}^{j-1} A[j][k]^2 */
    /* Address of A[j][j]: A + (j*n + j)*8 */
    movq %r12, %rax
    imulq %r14, %rax         /* j*n */
    addq %r14, %rax          /* j*n + j */
    leaq (%r13,%rax,8), %r15  /* address of A[j][j] */
    
    /* Initialize sum = 0 in xmm0 */
    xorpd %xmm0, %xmm0
    
    /* Loop over k = 0 to j-1 */
    testq %r14, %r14
    jz .Lno_sum_diag        /* if j==0, skip sum */
    
    /* k = 0 */
    xorq %rcx, %rcx          /* k = 0 */
.Lsum_diag_loop:
    /* A[j][k] = A[j*n + k] */
    movq %r12, %rax
    imulq %r14, %rax         /* j*n */
    addq %rcx, %rax          /* j*n + k */
    movsd (%r13,%rax,8), %xmm1
    
    /* square and add */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    cmpq %r14, %rcx
    jl .Lsum_diag_loop
    
.Lno_sum_diag:
    /* d = A[j][j] - sum */
    movsd (%r15), %xmm1
    subsd %xmm0, %xmm1       /* d */
    
    /* Check if d > 0 */
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jbe .Lnot_positive       /* if d <= 0, return j+1 */
    
    /* sqrt(d) and store */
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%r15)      /* A[j][j] = sqrt(d) */
    
    /* Store sqrt(d) in xmm8 for later use */
    movapd %xmm1, %xmm8
    
    /* Inner loop: for i = j+1 to n-1 */
    leaq 1(%r14), %r15       /* i = j+1 */
    cmpq %r12, %r15
    jge .Lnext_j             /* if j+1 >= n, done with this j */
    
.Linner_loop:
    /* Compute A[i][j] - sum_{k=0}^{j-1} A[i][k] * A[j][k] */
    
    /* Initialize sum = 0 */
    xorpd %xmm0, %xmm0
    
    /* Loop over k = 0 to j-1 */
    testq %r14, %r14
    jz .Lno_sum_inner       /* if j==0, skip sum */
    
    xorq %rcx, %rcx          /* k = 0 */
.Lsum_inner_loop:
    /* A[i][k] = A[i*n + k] */
    movq %r12, %rax
    imulq %r15, %rax         /* i*n */
    addq %rcx, %rax          /* i*n + k */
    movsd (%r13,%rax,8), %xmm2
    
    /* A[j][k] = A[j*n + k] */
    movq %r12, %rax
    imulq %r14, %rax         /* j*n */
    addq %rcx, %rax          /* j*n + k */
    movsd (%r13,%rax,8), %xmm3
    
    /* multiply and add */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    incq %rcx
    cmpq %r14, %rcx
    jl .Lsum_inner_loop
    
.Lno_sum_inner:
    /* A[i][j] = (A[i][j] - sum) / A[j][j] */
    movq %r12, %rax
    imulq %r15, %rax         /* i*n */
    addq %r14, %rax          /* i*n + j */
    movsd (%r13,%rax,8), %xmm1  /* A[i][j] */
    subsd %xmm0, %xmm1       /* A[i][j] - sum */
    divsd %xmm8, %xmm1       /* / A[j][j] */
    movsd %xmm1, (%r13,%rax,8)  /* store result */
    
    /* next i */
    incq %r15
    cmpq %r12, %r15
    jl .Linner_loop
    
.Lnext_j:
    /* next j */
    incq %r14
    jmp .Louter_loop
    
.Lnot_positive:
    /* return j+1 */
    leaq 1(%r14), %rax
    jmp .Ldone
    
.Lreturn_zero:
    xorl %eax, %eax          /* return 0 */
    
.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
    .size cholesky, .-cholesky
