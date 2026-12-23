.globl trmm
.text

/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Arguments (System V calling convention):
 *   rdi = m
 *   rsi = n
 *   xmm0 = alpha
 *   rdx = A (pointer)
 *   rcx = B (pointer)
 *
 * Computes: B := alpha * A^T * B
 * where A is m x m unit lower triangular (only lower triangle used, diagonal is 1)
 * and B is m x n
 *
 * A^T is upper triangular with unit diagonal
 * We compute row i of result as: alpha * (sum over k <= i of A^T[i,k] * B[k,:])
 *                               = alpha * (sum over k <= i of A[k,i] * B[k,:])
 */

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Store alpha on stack for later use */
    movsd %xmm0, (%rsp)
    
    /* Handle edge case: if m or n is 0, do nothing */
    test %rdi, %rdi
    jz .done
    test %rsi, %rsi
    jz .done
    
    /* m in rdi, n in rsi, A in rdx, B in rcx */
    mov %rdi, %r12    /* r12 = m */
    mov %rsi, %r13    /* r13 = n */
    mov %rdx, %r14    /* r14 = A */
    mov %rcx, %r15    /* r15 = B */
    
    xor %r8, %r8      /* r8 = i (current row) */
    
.row_loop:
    cmp %r8, %r12
    jle .done
    
    /* Process row i of B */
    xor %r9, %r9      /* r9 = j (current column) */
    
.col_loop:
    cmp %r9, %r13
    jge .next_row
    
    /* Compute B[i,j] = alpha * (sum_{k=0}^{i} A[k,i] * B[k,j]) */
    movsd (%rsp), %xmm1    /* xmm1 = alpha */
    xorpd %xmm2, %xmm2    /* xmm2 = 0 (accumulator) */
    
    xor %r10, %r10        /* r10 = k */
    
.sum_loop:
    cmp %r10, %r8
    jg .sum_done
    
    /* Load A[k,i] = A[k*m + i] */
    mov %r10, %rax
    imul %r12, %rax       /* rax = k*m */
    add %r8, %rax         /* rax = k*m + i */
    movsd (%r14,%rax,8), %xmm3    /* xmm3 = A[k,i] */
    
    /* Load B[k,j] = B[k*n + j] */
    mov %r10, %rax
    imul %r13, %rax       /* rax = k*n */
    add %r9, %rax         /* rax = k*n + j */
    movsd (%r15,%rax,8), %xmm4    /* xmm4 = B[k,j] */
    
    /* Accumulate A[k,i] * B[k,j] */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .sum_loop
    
.sum_done:
    /* Also add diagonal term: A[i,i] = 1, so add B[i,j] */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    
    /* Multiply by alpha and store in B[i,j] */
    mulsd %xmm1, %xmm2
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm2, (%r15,%rax,8)
    
    inc %r9
    jmp .col_loop
    
.next_row:
    inc %r8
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
