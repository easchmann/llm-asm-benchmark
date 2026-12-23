/* mvt: x86-64 assembly implementation
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 * 
 * Arguments (System V calling convention):
 * rdi = n
 * rsi = x1
 * rdx = x2
 * rcx = y_1
 * r8  = y_2
 * r9  = A
 */

.globl mvt
.text

mvt:
    /* Prologue */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Register assignments:
     * rdi = n
     * rsi = x1
     * rdx = x2
     * rcx = y_1
     * r8  = y_2
     * r9  = A
     * rbx = loop counter (i)
     * r10 = loop counter (j)
     * r12 = n (preserved copy)
     * r13 = x1 pointer
     * r14 = x2 pointer
     */
    
    mov %rdi, %r12      /* r12 = n */
    mov %rsi, %r13      /* r13 = x1 */
    mov %rdx, %r14      /* r14 = x2 */
    
    /* First loop: x1[i] += A[i*n + j] * y_1[j] */
    xor %rbx, %rbx      /* rbx = i = 0 */
    
.L1_outer:
    cmp %r12, %rbx      /* if (i >= n) break */
    jge .L2_start
    
    movsd (%r13, %rbx, 8), %xmm0  /* xmm0 = x1[i] */
    
    xor %r10, %r10      /* r10 = j = 0 */
    
.L1_inner:
    cmp %r12, %r10      /* if (j >= n) break */
    jge .L1_inner_end
    
    /* Calculate offset: A[i*n + j] = A + (i*n + j)*8 */
    mov %rbx, %rax
    imul %r12, %rax     /* rax = i*n */
    add %r10, %rax      /* rax = i*n + j */
    shl $3, %rax        /* rax = (i*n + j)*8 */
    
    movsd (%r9, %rax), %xmm1        /* xmm1 = A[i*n + j] */
    movsd (%rcx, %r10, 8), %xmm2    /* xmm2 = y_1[j] */
    mulsd %xmm2, %xmm1              /* xmm1 = A[i*n + j] * y_1[j] */
    addsd %xmm1, %xmm0              /* xmm0 += xmm1 */
    
    inc %r10
    jmp .L1_inner
    
.L1_inner_end:
    movsd %xmm0, (%r13, %rbx, 8)  /* x1[i] = xmm0 */
    inc %rbx
    jmp .L1_outer
    
    /* Second loop: x2[i] += A[j*n + i] * y_2[j] */
.L2_start:
    xor %rbx, %rbx      /* rbx = i = 0 */
    
.L2_outer:
    cmp %r12, %rbx      /* if (i >= n) break */
    jge .L2_done
    
    movsd (%r14, %rbx, 8), %xmm0  /* xmm0 = x2[i] */
    
    xor %r10, %r10      /* r10 = j = 0 */
    
.L2_inner:
    cmp %r12, %r10      /* if (j >= n) break */
    jge .L2_inner_end
    
    /* Calculate offset: A[j*n + i] = A + (j*n + i)*8 */
    mov %r10, %rax
    imul %r12, %rax     /* rax = j*n */
    add %rbx, %rax      /* rax = j*n + i */
    shl $3, %rax        /* rax = (j*n + i)*8 */
    
    movsd (%r9, %rax), %xmm1        /* xmm1 = A[j*n + i] */
    movsd (%r8, %r10, 8), %xmm2     /* xmm2 = y_2[j] */
    mulsd %xmm2, %xmm1              /* xmm1 = A[j*n + i] * y_2[j] */
    addsd %xmm1, %xmm0              /* xmm0 += xmm1 */
    
    inc %r10
    jmp .L2_inner
    
.L2_inner_end:
    movsd %xmm0, (%r14, %rbx, 8)  /* x2[i] = xmm0 */
    inc %rbx
    jmp .L2_outer
    
.L2_done:
    /* Epilogue */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
