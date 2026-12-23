/* x86-64 assembly implementation of trmm function
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Computes: B := alpha * A^T * B
 * where A is unit lower triangular (m x m) and B is (m x n)
 * Both matrices are stored row-major
 */

.globl trmm
.text
.align 16
trmm:
    /* Arguments (System V AMD64 ABI):
     * rdi = m
     * rsi = n
     * xmm0 = alpha (double)
     * rdx = A pointer
     * rcx = B pointer
     */
    
    push %rbp
    mov %rsp, %rbp
    
    /* Save registers and allocate stack space for alpha */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = m */
    mov %rsi, %r13           /* r13 = n */
    movsd %xmm0, (%rsp)      /* save alpha on stack */
    mov %rdx, %r14           /* r14 = A */
    mov %rcx, %r15           /* r15 = B */
    
    /* Check if m or n is 0 */
    cmp $0, %r12
    jle .done
    cmp $0, %r13
    jle .done
    
    /* Main algorithm: B := alpha * A^T * B
     * Since A is unit lower triangular, A^T is unit upper triangular
     * Process row by row of B
     */
    
    xor %r9, %r9             /* r9 = i (row index) */
    
.row_loop:
    cmp %r12, %r9
    jge .done
    
    /* Process row i of B */
    xor %r8, %r8             /* r8 = j (column index for B) */
    
.col_loop:
    cmp %r13, %r8
    jge .next_row
    
    /* Compute B_new[i,j] = alpha * sum(A^T[i,k] * B_old[k,j]) for k >= i
     * Since A is unit lower triangular, A^T[i,k] = A[k,i]
     * So we sum A[k,i] * B_old[k,j] for k >= i
     */
    
    xorpd %xmm1, %xmm1      /* xmm1 = accumulator for dot product */
    mov %r9, %r10            /* r10 = k (starts at i) */
    
.sum_loop:
    cmp %r12, %r10
    jge .sum_done
    
    /* Load A[k,i] */
    mov %r10, %rax
    imul %r12, %rax          /* offset = k * m */
    add %r9, %rax            /* offset += i */
    movsd (%r14,%rax,8), %xmm2  /* xmm2 = A[k,i] */
    
    /* Load B_old[k,j] */
    mov %r10, %rax
    imul %r13, %rax          /* offset = k * n */
    add %r8, %rax            /* offset += j */
    movsd (%r15,%rax,8), %xmm3  /* xmm3 = B_old[k,j] */
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .sum_loop
    
.sum_done:
    /* Multiply by alpha */
    movsd (%rsp), %xmm0
    mulsd %xmm0, %xmm1
    
    /* Store result in B[i,j] */
    mov %r9, %rax
    imul %r13, %rax          /* offset = i * n */
    add %r8, %rax            /* offset += j */
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r8
    jmp .col_loop
    
.next_row:
    inc %r9
    jmp .row_loop
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
