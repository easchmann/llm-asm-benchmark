/* x86-64 assembly implementation of trmm function
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Arguments (System V calling convention):
 * rdi = m (number of rows/cols in A)
 * rsi = n (number of columns in B)
 * rdx = alpha (scalar, double)
 * rcx = A (pointer to m x m lower triangular matrix)
 * r8  = B (pointer to m x n matrix)
 */

.globl trmm
.type trmm, @function

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Save arguments */
    mov %rdi, %r12      /* m */
    mov %rsi, %r13      /* n */
    movsd %xmm0, -8(%rbp)  /* alpha on stack */
    mov %rcx, %r14      /* A */
    mov %r8, %r15       /* B */
    
    /* Check if m or n is 0 */
    test %r12, %r12
    jle .Ldone
    test %r13, %r13
    jle .Ldone
    
    /* We need to compute B = alpha * A^T * B
     * A is unit lower triangular (m x m)
     * B is m x n
     * A^T is unit upper triangular
     * 
     * Process column by column of B from right to left (to use forward substitution)
     * For each column j of B:
     *   For i from m-1 down to 0:
     *     B[i,j] = alpha * B[i,j] + sum over k < i of A[k,i] * B[k,j]
     */
    
    xor %r10, %r10      /* j = 0 (column index) */
    
.Lcol_loop:
    cmp %r13, %r10
    jge .Ldone
    
    /* Process column j */
    mov %r12, %r11      /* i = m */
    dec %r11            /* i = m-1 */
    
.Lrow_loop:
    cmp $0, %r11
    jl .Lnext_col
    
    /* Compute B[i,j] = alpha * B[i,j] + sum(A[k,i] * B[k,j] for k=0..i-1)
     * Index of B[i,j] = i*n + j
     */
    mov %r11, %rax
    imul %r13, %rax     /* rax = i*n */
    add %r10, %rax      /* rax = i*n + j */
    
    movsd (%r15,%rax,8), %xmm1  /* xmm1 = B[i,j] */
    movsd -8(%rbp), %xmm0       /* xmm0 = alpha */
    mulsd %xmm0, %xmm1          /* xmm1 = alpha * B[i,j] */
    
    /* Sum loop: for k = 0 to i-1 */
    xor %rbx, %rbx      /* k = 0 */
    
.Lsum_loop:
    cmp %r11, %rbx
    jge .Lsum_done
    
    /* A is lower triangular: A[i,k] is at index i*m + k where i > k
     * We want A^T, so we need A[k,i] which is at index k*m + i
     * But A is lower triangular, so A[k,i] = 0 for k < i
     * We need to access A[i,k] (the element in A at row i, col k)
     * Index: i*m + k
     */
    mov %r11, %rax
    imul %r12, %rax     /* rax = i*m */
    add %rbx, %rax      /* rax = i*m + k */
    
    movsd (%r14,%rax,8), %xmm2  /* xmm2 = A[i,k] */
    
    /* B[k,j] is at index k*n + j */
    mov %rbx, %rax
    imul %r13, %rax     /* rax = k*n */
    add %r10, %rax      /* rax = k*n + j */
    
    movsd (%r15,%rax,8), %xmm3  /* xmm3 = B[k,j] */
    mulsd %xmm2, %xmm3          /* xmm3 = A[i,k] * B[k,j] */
    addsd %xmm3, %xmm1          /* xmm1 += A[i,k] * B[k,j] */
    
    inc %rbx
    jmp .Lsum_loop
    
.Lsum_done:
    /* Store B[i,j] = xmm1 */
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r15,%rax,8)
    
    dec %r11
    jmp .Lrow_loop
    
.Lnext_col:
    inc %r10
    jmp .Lcol_loop
    
.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
