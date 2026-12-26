/* x86-64 assembly implementation of trmm function
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Computes: B := alpha * A^T * B
 * where A is unit lower triangular (m x m) and B is (m x n)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = m
 * rsi = n
 * xmm0 = alpha (double)
 * rdx = A (pointer)
 * rcx = B (pointer)
 */

.globl trmm
.type trmm, @function
trmm:
    /* Prologue */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = m */
    mov %rsi, %r13           /* r13 = n */
    movsd %xmm0, -8(%rbp)    /* save alpha on stack */
    mov %rdx, %r14           /* r14 = A */
    mov %rcx, %r15           /* r15 = B */
    
    /* Check if m or n is 0 */
    test %r12, %r12
    jle .done
    test %r13, %r13
    jle .done
    
    /* We'll compute B := alpha * A^T * B
     * 
     * Strategy: For each row i of B (0 to m-1):
     *   B[i, :] := alpha * sum_{k=i}^{m-1} A[k, i] * B[k, :]
     * 
     * This is because A^T[i, k] = A[k, i] and we only use A[k, i] where k >= i
     * (since A is unit lower triangular with 1's on diagonal)
     */
    
    xor %r8, %r8             /* r8 = i (row index) */
    
.loop_i:
    cmp %r8, %r12
    jle .done
    
    /* For row i, initialize with B[i, :] * alpha (from A^T[i, i] = 1) */
    mov %r8, %r9             /* r9 = i */
    imul %r13, %r9           /* r9 = i * n (offset to B[i, 0]) */
    
    /* Load alpha into xmm1 */
    movsd -8(%rbp), %xmm1
    
    /* Multiply B[i, :] by alpha and store back */
    xor %r10, %r10           /* r10 = j (column index) */
    
.loop_j_init:
    cmp %r10, %r13
    jge .loop_j_init_end
    
    mov %r9, %rax            /* rax = i*n */
    add %r10, %rax           /* rax = i*n + j */
    movsd (%r15, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %r10
    jmp .loop_j_init
    
.loop_j_init_end:
    
    /* Now add contributions from A^T[i, k] * B[k, :] for k = i+1 to m-1 */
    mov %r8, %r11            /* r11 = k, start from i+1 */
    inc %r11
    
.loop_k:
    cmp %r11, %r12
    jge .next_i
    
    /* Get A[k, i] (which is A^T[i, k]) */
    mov %r11, %rax
    imul %r12, %rax          /* rax = k * m */
    add %r8, %rax            /* rax = k*m + i */
    movsd (%r14, %rax, 8), %xmm2  /* xmm2 = A[k, i] */
    
    /* Add A[k, i] * B[k, :] to B[i, :] */
    mov %r11, %rax
    imul %r13, %rax          /* rax = k * n (offset to B[k, 0]) */
    
    xor %r10, %r10           /* r10 = j */
    
.loop_j_add:
    cmp %r10, %r13
    jge .loop_j_add_end
    
    /* B[i, j] += A[k, i] * B[k, j] */
    mov %r9, %rbx            /* rbx = i*n */
    add %r10, %rbx           /* rbx = i*n + j (index in B[i, :]) */
    
    mov %rax, %rcx
    add %r10, %rcx           /* rcx = k*n + j (index in B[k, :]) */
    
    movsd (%r15, %rbx, 8), %xmm3  /* xmm3 = B[i, j] */
    movsd (%r15, %rcx, 8), %xmm4  /* xmm4 = B[k, j] */
    mulsd %xmm2, %xmm4            /* xmm4 = A[k, i] * B[k, j] */
    addsd %xmm4, %xmm3            /* xmm3 = B[i, j] + A[k, i] * B[k, j] */
    movsd %xmm3, (%r15, %rbx, 8)  /* store back */
    
    inc %r10
    jmp .loop_j_add
    
.loop_j_add_end:
    
    inc %r11
    jmp .loop_k
    
.next_i:
    inc %r8
    jmp .loop_i
    
.done:
    /* Epilogue */
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
