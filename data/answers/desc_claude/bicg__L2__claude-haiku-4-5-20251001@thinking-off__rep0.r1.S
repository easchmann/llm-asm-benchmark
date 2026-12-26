/* bicg: Compute s = A^T r and q = A p
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = m (number of columns)
 *   rsi = n (number of rows)
 *   rdx = A (pointer to n x m matrix, row-major)
 *   rcx = s (pointer to output vector, length m)
 *   r8  = q (pointer to output vector, length n)
 *   r9  = p (pointer to input vector, length m)
 *   [rsp+8] = r (pointer to input vector, length n)
 */

.text
.globl bicg
.type bicg, @function

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments for later use */
    mov %rdi, %r12      /* m */
    mov %rsi, %r13      /* n */
    mov %rdx, %r14      /* A */
    mov %rcx, %r15      /* s */
    /* r8 = q (in r8) */
    /* r9 = p (in r9) */
    mov 16(%rbp), %rbx  /* r (from stack) */
    
    /* Initialize s to zero (length m) */
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    cmp $0, %r12
    je .init_s_done
.init_s_loop:
    cmp %rcx, %r12
    je .init_s_done
    movsd %xmm0, (%r15, %rcx, 8)
    add $1, %rcx
    jmp .init_s_loop
.init_s_done:
    
    /* Initialize q to zero (length n) */
    xor %rcx, %rcx
    cmp $0, %r13
    je .init_q_done
.init_q_loop:
    cmp %rcx, %r13
    je .init_q_done
    movsd %xmm0, (%r8, %rcx, 8)
    add $1, %rcx
    jmp .init_q_loop
.init_q_done:
    
    /* Compute s = A^T r and q = A p
     * For each row i of A (0 to n-1):
     *   For each column j of A (0 to m-1):
     *     s[j] += A[i*m + j] * r[i]
     *     q[i] += A[i*m + j] * p[j]
     */
    
    xor %rsi, %rsi      /* i = 0 (row counter) */
.row_loop:
    cmp %rsi, %r13
    je .row_loop_done
    
    /* Load r[i] */
    movsd (%rbx, %rsi, 8), %xmm0
    
    /* Initialize temp for q[i] accumulation */
    xorpd %xmm1, %xmm1
    
    xor %rdx, %rdx      /* j = 0 (column counter) */
.col_loop:
    cmp %rdx, %r12
    je .col_loop_done
    
    /* Load A[i*m + j] */
    mov %rsi, %rax
    imul %r12, %rax
    add %rdx, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    /* s[j] += A[i*m + j] * r[i] */
    movsd (%r15, %rdx, 8), %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r15, %rdx, 8)
    
    /* q[i] += A[i*m + j] * p[j] */
    movsd (%r9, %rdx, 8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm1
    
    add $1, %rdx
    jmp .col_loop
    
.col_loop_done:
    /* Store q[i] */
    movsd %xmm1, (%r8, %rsi, 8)
    
    add $1, %rsi
    jmp .row_loop
    
.row_loop_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
