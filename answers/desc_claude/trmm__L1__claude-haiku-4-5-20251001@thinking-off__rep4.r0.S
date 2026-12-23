.globl trmm
.text

/* 
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 * 
 * Algorithm:
 * for i = 0 to m-1:
 *   for j = 0 to n-1:
 *     B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * We'll process this row by row, computing the sum for each (i,j) pair.
 */

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12        /* m */
    mov %rsi, %r13        /* n */
    movsd %xmm0, -8(%rsp) /* alpha (store on stack) */
    sub $8, %rsp
    mov %rdx, %r14        /* A */
    mov %rcx, %r15        /* B */
    
    /* Check if m <= 0 or n <= 0 */
    cmp $0, %r12
    jle .Ldone
    cmp $0, %r13
    jle .Ldone
    
    xor %r8, %r8          /* i = 0 */
    
.Louter_i:
    cmp %r8, %r12
    jle .Ldone
    
    xor %r9, %r9          /* j = 0 */
    
.Louter_j:
    cmp %r9, %r13
    jle .Lnext_i
    
    /* Compute sum for B[i][j] */
    xorpd %xmm1, %xmm1    /* sum = 0 */
    
    mov %r8, %r10
    add $1, %r10          /* k = i + 1 */
    
.Linner_k:
    cmp %r10, %r12
    jle .Lsum_done
    
    /* A[k][i] is at A + k*m + i */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    shl $3, %rax          /* multiply by 8 for double */
    movsd (%r14, %rax), %xmm2  /* A[k][i] */
    
    /* B[k][j] is at B + k*n + j */
    mov %r10, %rax
    imul %r13, %rax
    add %r9, %rax
    shl $3, %rax          /* multiply by 8 for double */
    movsd (%r15, %rax), %xmm3  /* B[k][j] */
    
    /* sum += A[k][i] * B[k][j] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %r10
    jmp .Linner_k
    
.Lsum_done:
    /* B[i][j] is at B + i*n + j */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    shl $3, %rax          /* multiply by 8 for double */
    
    /* Load B[i][j] */
    movsd (%r15, %rax), %xmm2
    
    /* B[i][j] = alpha * (B[i][j] + sum) */
    addsd %xmm1, %xmm2
    movsd -8(%rsp), %xmm0
    mulsd %xmm0, %xmm2
    
    /* Store B[i][j] */
    movsd %xmm2, (%r15, %rax)
    
    add $1, %r9
    jmp .Louter_j
    
.Lnext_i:
    add $1, %r8
    jmp .Louter_i
    
.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
