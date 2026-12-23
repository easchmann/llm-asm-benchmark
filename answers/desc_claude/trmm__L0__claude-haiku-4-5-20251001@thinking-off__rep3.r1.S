/* x86-64 assembly implementation of trmm function
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Arguments (System V calling convention):
 * rdi = m
 * rsi = n
 * xmm0 = alpha
 * rdx = A (pointer)
 * rcx = B (pointer)
 */

.globl trmm
.type trmm, @function

trmm:
    push %rbp
    mov %rsp, %rbp
    
    /* Save callee-saved registers we'll use */
    push %rbx
    push %r12
    push %r13
    push %r14
    
    /* Save alpha in r14 as a double (using movq to preserve bit pattern) */
    movq %xmm0, %r14
    
    /* Setup registers:
     * rdi = m
     * rsi = n
     * rdx = A
     * rcx = B
     * r8 = loop variable i
     * r9 = loop variable j
     * r10 = loop variable k
     * r14 = alpha (as bits)
     */
    
    xor %r8, %r8        /* i = 0 */
    
.Li_loop:
    cmp %rdi, %r8       /* if i >= m, break */
    jge .Li_end
    
    xor %r9, %r9        /* j = 0 */
    
.Lj_loop:
    cmp %rsi, %r9       /* if j >= n, break */
    jge .Lj_end
    
    /* Calculate B[i * n + j] index */
    mov %r8, %rax
    imul %rsi, %rax     /* rax = i * n */
    add %r9, %rax       /* rax = i * n + j */
    lea (%rcx, %rax, 8), %r11  /* r11 = &B[i*n + j] */
    
    movsd (%r11), %xmm1 /* xmm1 = B[i*n + j] */
    
    /* Inner loop: for k = i+1 to m-1 */
    mov %r8, %r10
    inc %r10            /* k = i + 1 */
    
.Lk_loop:
    cmp %rdi, %r10      /* if k >= m, break */
    jge .Lk_end
    
    /* Calculate A[k * m + i] index */
    mov %r10, %rax
    imul %rdi, %rax     /* rax = k * m */
    add %r8, %rax       /* rax = k * m + i */
    lea (%rdx, %rax, 8), %r12  /* r12 = &A[k*m + i] */
    
    /* Calculate B[k * n + j] index */
    mov %r10, %rax
    imul %rsi, %rax     /* rax = k * n */
    add %r9, %rax       /* rax = k * n + j */
    lea (%rcx, %rax, 8), %r13  /* r13 = &B[k*n + j] */
    
    movsd (%r12), %xmm2 /* xmm2 = A[k*m + i] */
    movsd (%r13), %xmm3 /* xmm3 = B[k*n + j] */
    
    mulsd %xmm2, %xmm3  /* xmm3 = A[k*m + i] * B[k*n + j] */
    addsd %xmm3, %xmm1  /* xmm1 += xmm3 */
    
    inc %r10
    jmp .Lk_loop
    
.Lk_end:
    /* B[i*n + j] = alpha * B[i*n + j] */
    movq %r14, %xmm0    /* xmm0 = alpha (restore from r14) */
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r11)  /* Store result back */
    
    inc %r9
    jmp .Lj_loop
    
.Lj_end:
    inc %r8
    jmp .Li_loop
    
.Li_end:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
