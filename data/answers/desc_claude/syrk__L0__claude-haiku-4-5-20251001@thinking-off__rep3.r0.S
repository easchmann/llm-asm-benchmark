/* x86-64 assembly implementation of syrk function
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * Arguments (System V calling convention):
 * rdi = n
 * rsi = m
 * rdx = alpha (xmm0)
 * rcx = beta (xmm1)
 * r8 = C
 * r9 = A
 */

.globl syrk
.type syrk, @function
syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = m */
    movsd %xmm0, -8(%rbp)    /* save alpha */
    movsd %xmm1, -16(%rbp)   /* save beta */
    mov %r8, %r14            /* r14 = C */
    mov %r9, %r15            /* r15 = A */
    
    xor %rbx, %rbx           /* rbx = i (outer loop counter) */
    
.loop_i:
    cmp %rbx, %r12           /* if i >= n, done */
    jle .done
    
    /* First, multiply C[i*n + j] by beta for j <= i */
    xor %rcx, %rcx           /* rcx = j */
    
.loop_j_beta:
    cmp %rcx, %rbx           /* if j > i, done with beta loop */
    jl .beta_done
    
    /* C[i*n + j] *= beta */
    mov %rbx, %rax
    imul %r12, %rax          /* rax = i*n */
    add %rcx, %rax           /* rax = i*n + j */
    movsd -16(%rbp), %xmm1   /* load beta */
    mulsd (%r14, %rax, 8), %xmm1
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %rcx
    jmp .loop_j_beta
    
.beta_done:
    /* Now compute: C[i*n + j] += alpha * A[i*m + k] * A[j*m + k] for k=0..m-1, j=0..i */
    xor %r10, %r10           /* r10 = k (inner loop counter) */
    
.loop_k:
    cmp %r10, %r13           /* if k >= m, done with k loop */
    jle .k_done
    
    /* Load A[i*m + k] */
    mov %rbx, %rax
    imul %r13, %rax          /* rax = i*m */
    add %r10, %rax           /* rax = i*m + k */
    movsd (%r15, %rax, 8), %xmm2  /* xmm2 = A[i*m + k] */
    
    xor %rcx, %rcx           /* rcx = j */
    
.loop_j_k:
    cmp %rcx, %rbx           /* if j > i, done with j loop */
    jl .j_done
    
    /* Load A[j*m + k] */
    mov %rcx, %rax
    imul %r13, %rax          /* rax = j*m */
    add %r10, %rax           /* rax = j*m + k */
    movsd (%r15, %rax, 8), %xmm3  /* xmm3 = A[j*m + k] */
    
    /* Compute alpha * A[i*m + k] * A[j*m + k] */
    movsd -8(%rbp), %xmm0    /* load alpha */
    mulsd %xmm2, %xmm0       /* xmm0 = alpha * A[i*m + k] */
    mulsd %xmm3, %xmm0       /* xmm0 = alpha * A[i*m + k] * A[j*m + k] */
    
    /* Add to C[i*n + j] */
    mov %rbx, %rax
    imul %r12, %rax          /* rax = i*n */
    add %rcx, %rax           /* rax = i*n + j */
    addsd (%r14, %rax, 8), %xmm0
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %rcx
    jmp .loop_j_k
    
.j_done:
    inc %r10
    jmp .loop_k
    
.k_done:
    inc %rbx
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
