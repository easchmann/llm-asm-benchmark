/* x86-64 assembly implementation of syrk function
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * Arguments (System V calling convention):
 * rdi = n
 * rsi = m
 * rdx = alpha (in xmm0 for doubles)
 * rcx = beta (in xmm1 for doubles)
 * r8 = C
 * r9 = A
 */

.globl syrk
.type syrk, @function
syrk:
    /* No need to save callee-saved registers if we use volatile registers */
    /* rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A */
    
    test %rdi, %rdi          /* if n <= 0, return */
    jle .done
    
    xor %rax, %rax           /* rax = i (outer loop) */
    
.loop_i:
    cmp %rax, %rdi           /* if i >= n, done */
    jge .done
    
    /* First pass: C[i*n + j] *= beta for j <= i */
    xor %rcx, %rcx           /* rcx = j */
    
.loop_j_beta:
    cmp %rcx, %rax           /* if j > i, done with beta loop */
    jg .beta_done
    
    /* C[i*n + j] *= beta */
    /* index = i*n + j */
    mov %rax, %r10
    imul %rdi, %r10          /* r10 = i*n */
    add %rcx, %r10           /* r10 = i*n + j */
    
    movsd (%r8, %r10, 8), %xmm2  /* load C[i*n + j] */
    mulsd %xmm1, %xmm2            /* C[i*n + j] *= beta */
    movsd %xmm2, (%r8, %r10, 8)   /* store back */
    
    inc %rcx
    jmp .loop_j_beta
    
.beta_done:
    /* Second pass: C[i*n + j] += alpha * A[i*m + k] * A[j*m + k] for k=0..m-1, j=0..i */
    xor %r10, %r10           /* r10 = k */
    
.loop_k:
    cmp %r10, %rsi           /* if k >= m, done with k loop */
    jge .k_done
    
    /* Load A[i*m + k] */
    mov %rax, %r11
    imul %rsi, %r11          /* r11 = i*m */
    add %r10, %r11           /* r11 = i*m + k */
    movsd (%r9, %r11, 8), %xmm2  /* xmm2 = A[i*m + k] */
    
    xor %rcx, %rcx           /* rcx = j */
    
.loop_j_k:
    cmp %rcx, %rax           /* if j > i, done with j loop */
    jg .j_done
    
    /* Load A[j*m + k] */
    mov %rcx, %r11
    imul %rsi, %r11          /* r11 = j*m */
    add %r10, %r11           /* r11 = j*m + k */
    movsd (%r9, %r11, 8), %xmm3  /* xmm3 = A[j*m + k] */
    
    /* Compute alpha * A[i*m + k] * A[j*m + k] */
    movsd %xmm0, %xmm4       /* xmm4 = alpha */
    mulsd %xmm2, %xmm4       /* xmm4 = alpha * A[i*m + k] */
    mulsd %xmm3, %xmm4       /* xmm4 = alpha * A[i*m + k] * A[j*m + k] */
    
    /* Add to C[i*n + j] */
    mov %rax, %r11
    imul %rdi, %r11          /* r11 = i*n */
    add %rcx, %r11           /* r11 = i*n + j */
    addsd (%r8, %r11, 8), %xmm4
    movsd %xmm4, (%r8, %r11, 8)
    
    inc %rcx
    jmp .loop_j_k
    
.j_done:
    inc %r10
    jmp .loop_k
    
.k_done:
    inc %rax
    jmp .loop_i
    
.done:
    ret
