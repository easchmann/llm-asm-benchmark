/* trmm: B = alpha * A^T * B
 * Arguments (System V calling convention):
 * rdi = m (number of rows in A and B, columns in A)
 * rsi = n (number of columns in B)
 * xmm0 = alpha (double)
 * rdx = A (m x m, unit lower triangular, row-major)
 * rcx = B (m x n, row-major)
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
    
    /* Save parameters */
    mov %rdi, %r12      /* r12 = m */
    mov %rsi, %r13     /* r13 = n */
    movsd %xmm0, %xmm15 /* xmm15 = alpha */
    mov %rdx, %r14     /* r14 = A */
    mov %rcx, %r15     /* r15 = B */
    
    /* Check if m or n is 0 */
    test %r12, %r12
    jz .Ldone
    test %r13, %r13
    jz .Ldone
    
    /* B = alpha * A^T * B
     * Since A is unit lower triangular (ones on diagonal, zeros above),
     * A^T is unit upper triangular (ones on diagonal, zeros below).
     * We compute B := alpha * A^T * B by processing columns of A^T.
     * Column i of A^T is row i of A.
     */
    
    xor %r8, %r8        /* r8 = i (current row of A / column of A^T) */
    
.Louter_i:
    cmp %r8, %r12
    jge .Ldone
    
    /* Process row i of A (column i of A^T)
     * For j = i to m-1: B[j, :] += A[i, j] * B[i, :]
     * But A^T[i, j] = A[j, i], and we need A[i, j] which is in position i*m + j
     * Actually: (A^T * B)[i, k] = sum_j A^T[i, j] * B[j, k]
     *                            = sum_j A[j, i] * B[j, k]
     */
    
    /* For row i of B, multiply by alpha first */
    xor %r9, %r9        /* r9 = j (column of B) */
    
.Lmultiply_alpha:
    cmp %r9, %r13
    jge .Lcompute_trmm
    
    /* B[i, j] *= alpha */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax       /* rax = i*n + j */
    movsd (%r15, %rax, 8), %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r9
    jmp .Lmultiply_alpha
    
.Lcompute_trmm:
    /* Now compute: B[i, :] := alpha * A^T[i, :] * B
     * But A^T is unit upper triangular, so A^T[i, i] = 1 (already handled)
     * and A^T[i, j] = 0 for j < i
     * For j > i: A^T[i, j] = A[j, i]
     * So: temp[k] = sum_{j > i} A[j, i] * B[j, k] for each k
     * B[i, k] += alpha * temp[k]
     */
    
    mov %r8, %r10
    inc %r10            /* r10 = i + 1 */
    
.Linner_j:
    cmp %r10, %r12
    jge .Lnext_i
    
    /* Get A[r10, r8] = A[(r10*m + r8)] */
    mov %r10, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r14, %rax, 8), %xmm2  /* xmm2 = A[r10, r8] */
    
    /* Multiply row r10 of B by A[r10, r8] and accumulate into row r8 of B */
    xor %r9, %r9
    
.Laccumulate:
    cmp %r9, %r13
    jge .Lincrement_j
    
    /* B[r8, r9] += alpha * A[r10, r8] * B[r10, r9] */
    mov %r10, %rax
    imul %r13, %rax
    add %r9, %rax       /* rax = r10*n + r9 */
    movsd (%r15, %rax, 8), %xmm1  /* xmm1 = B[r10, r9] */
    
    mulsd %xmm2, %xmm1  /* xmm1 = A[r10, r8] * B[r10, r9] */
    mulsd %xmm15, %xmm1 /* xmm1 = alpha * ... */
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax       /* rax = r8*n + r9 */
    movsd (%r15, %rax, 8), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %r9
    jmp .Laccumulate
    
.Lincrement_j:
    inc %r10
    jmp .Linner_j
    
.Lnext_i:
    inc %r8
    jmp .Louter_i
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
