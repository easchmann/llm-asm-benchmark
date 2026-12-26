/* x86-64 assembly implementation of Cholesky factorization */

.globl cholesky

/*
 * cholesky(long n, double *A)
 * rdi = n
 * rsi = A (pointer to matrix)
 * 
 * Algorithm:
 * For k = 0 to n-1:
 *   L[k,k] = sqrt(A[k,k] - sum of L[k,j]^2 for j < k)
 *   if L[k,k] <= 0, return k+1
 *   For i = k+1 to n-1:
 *     L[i,k] = (A[i,k] - sum of L[i,j] * L[k,j] for j < k) / L[k,k]
 */

cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp          /* local variables */
    
    mov     %rdi, %r12         /* r12 = n */
    mov     %rsi, %r13         /* r13 = A */
    xor     %r14, %r14         /* r14 = k (outer loop) */
    xorpd   %xmm0, %xmm0       /* return value = 0 */
    
    test    %r12, %r12
    jle     .done
    
.outer_loop:
    cmp     %r14, %r12
    jle     .done
    
    /* Compute L[k,k] = sqrt(A[k,k] - sum of L[k,j]^2 for j < k) */
    mov     %r14, %rax
    imul    %r12, %rax
    add     %r14, %rax         /* rax = k*n + k (diagonal element) */
    movsd   (%r13,%rax,8), %xmm1  /* xmm1 = A[k,k] */
    
    xorpd   %xmm2, %xmm2       /* xmm2 = sum of squares */
    xor     %r15, %r15         /* r15 = j */
    
.sum_loop_k:
    cmp     %r14, %r15
    jge     .sum_done_k
    
    mov     %r14, %rax
    imul    %r12, %rax
    add     %r15, %rax         /* rax = k*n + j */
    movsd   (%r13,%rax,8), %xmm3  /* xmm3 = L[k,j] */
    mulsd   %xmm3, %xmm3       /* xmm3 = L[k,j]^2 */
    addsd   %xmm3, %xmm2       /* xmm2 += L[k,j]^2 */
    
    inc     %r15
    jmp     .sum_loop_k
    
.sum_done_k:
    subsd   %xmm2, %xmm1       /* xmm1 = A[k,k] - sum */
    
    /* Check if A[k,k] - sum <= 0 */
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    jbe     .not_pos_def
    
    /* Take square root */
    sqrtsd  %xmm1, %xmm1
    
    /* Store L[k,k] */
    mov     %r14, %rax
    imul    %r12, %rax
    add     %r14, %rax
    movsd   %xmm1, (%r13,%rax,8)
    
    /* Inner loop: for i = k+1 to n-1 */
    mov     %r14, %rbx
    inc     %rbx                /* rbx = k+1 (i starts at k+1) */
    
.inner_loop:
    cmp     %r12, %rbx
    jge     .inner_done
    
    /* Compute L[i,k] = (A[i,k] - sum of L[i,j] * L[k,j] for j < k) / L[k,k] */
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %r14, %rax         /* rax = i*n + k */
    movsd   (%r13,%rax,8), %xmm4  /* xmm4 = A[i,k] */
    
    xorpd   %xmm5, %xmm5       /* xmm5 = sum */
    xor     %r15, %r15         /* r15 = j */
    
.sum_loop_ij:
    cmp     %r14, %r15
    jge     .sum_done_ij
    
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %r15, %rax         /* rax = i*n + j */
    movsd   (%r13,%rax,8), %xmm6  /* xmm6 = L[i,j] */
    
    mov     %r14, %rax
    imul    %r12, %rax
    add     %r15, %rax         /* rax = k*n + j */
    movsd   (%r13,%rax,8), %xmm7  /* xmm7 = L[k,j] */
    
    mulsd   %xmm7, %xmm6       /* xmm6 = L[i,j] * L[k,j] */
    addsd   %xmm6, %xmm5       /* xmm5 += L[i,j] * L[k,j] */
    
    inc     %r15
    jmp     .sum_loop_ij
    
.sum_done_ij:
    subsd   %xmm5, %xmm4       /* xmm4 = A[i,k] - sum */
    
    /* Get L[k,k] from storage */
    mov     %r14, %rax
    imul    %r12, %rax
    add     %r14, %rax
    movsd   (%r13,%rax,8), %xmm1  /* xmm1 = L[k,k] */
    
    divsd   %xmm1, %xmm4       /* xmm4 = (A[i,k] - sum) / L[k,k] */
    
    /* Store L[i,k] */
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %r14, %rax
    movsd   %xmm4, (%r13,%rax,8)
    
    inc     %rbx
    jmp     .inner_loop
    
.inner_done:
    inc     %r14
    jmp     .outer_loop
    
.not_pos_def:
    /* Return k+1 */
    mov     %r14, %rax
    inc     %rax
    cvtsi2sdq %rax, %xmm0
    jmp     .cleanup
    
.done:
    xorpd   %xmm0, %xmm0
    
.cleanup:
    cvttsd2siq %xmm0, %rax
    
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
