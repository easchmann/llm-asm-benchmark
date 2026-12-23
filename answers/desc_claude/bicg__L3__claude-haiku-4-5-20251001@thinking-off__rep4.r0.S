.section .text
.globl bicg

/*
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 *
 * Arguments (System V AMD64 ABI):
 *   rdi = m
 *   rsi = n
 *   rdx = A (pointer to n x m matrix, row-major)
 *   rcx = s (pointer to m-element output vector)
 *   r8  = q (pointer to n-element output vector)
 *   r9  = p (pointer to m-element input vector)
 *   rsp+8 = r (pointer to n-element input vector) [first stack argument]
 *
 * Operations:
 *   s = A^T * r  (m-element result)
 *   q = A * p    (n-element result)
 */

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12        /* r12 = m */
    mov %rsi, %r13        /* r13 = n */
    mov %rdx, %r14        /* r14 = A */
    mov %rcx, %r15        /* r15 = s */
    /* rcx = s, r8 = q, r9 = p already in place */
    mov 16(%rbp), %rbx    /* rbx = r (from stack) */
    
    /* Initialize s with zeros */
    xor %rax, %rax
    test %r12, %r12
    jle .skip_s_init
    mov %r12, %rcx
    mov %r15, %rdi
.s_init_loop:
    movq $0, (%rdi)
    add $8, %rdi
    loop .s_init_loop
    
.skip_s_init:
    /* Now compute s = A^T * r and q = A * p */
    /* Process row by row of A */
    
    xor %r10, %r10        /* r10 = current row index i */
    
.row_loop:
    cmp %r13, %r10
    jge .done
    
    /* Process column by column for A*p and update s with A^T*r */
    /* For row i: q[i] = sum over j of A[i,j] * p[j]
     *            s[j] += A[i,j] * r[i]
     */
    
    xorpd %xmm0, %xmm0    /* xmm0 accumulates q[i] */
    movsd (%rbx, %r10, 8), %xmm1  /* xmm1 = r[i] */
    
    xor %r11, %r11        /* r11 = current column index j */
    
.col_loop:
    cmp %r12, %r11
    jge .col_loop_done
    
    /* A[i,j] is at rdx + (i*m + j)*8 */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r14, %rax, 8), %xmm2  /* xmm2 = A[i,j] */
    
    /* Update q[i] += A[i,j] * p[j] */
    movsd (%r9, %r11, 8), %xmm3   /* xmm3 = p[j] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    /* Update s[j] += A[i,j] * r[i] */
    movsd (%r14, %rax, 8), %xmm2  /* xmm2 = A[i,j] again */
    mulsd %xmm1, %xmm2             /* xmm2 = A[i,j] * r[i] */
    addsd (%r15, %r11, 8), %xmm2   /* xmm2 += s[j] */
    movsd %xmm2, (%r15, %r11, 8)   /* s[j] = xmm2 */
    
    inc %r11
    jmp .col_loop
    
.col_loop_done:
    /* Store q[i] */
    movsd %xmm0, (%r8, %r10, 8)
    
    inc %r10
    jmp .row_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
