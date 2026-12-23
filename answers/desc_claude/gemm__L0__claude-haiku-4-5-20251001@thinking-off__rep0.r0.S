/* x86-64 assembly implementation of gemm function
 * void gemm(long ni, long nj, long nk, double alpha, double beta, 
 *           double *C, const double *A, const double *B)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * xmm0 = alpha (double)
 * xmm1 = beta (double)
 * r8 = C
 * r9 = A
 * stack+8 = B
 */

.section .text
.globl gemm
.type gemm, @function

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments and prepare */
    mov %rdi, %r12          /* r12 = ni */
    mov %rsi, %r13          /* r13 = nj */
    mov %rdx, %r14          /* r14 = nk */
    movsd %xmm0, %xmm2      /* xmm2 = alpha */
    movsd %xmm1, %xmm3      /* xmm3 = beta */
    mov %r8, %r15           /* r15 = C */
    mov %r9, %rbx           /* rbx = A */
    mov 16(%rbp), %rcx      /* rcx = B */
    
    /* Broadcast beta to xmm4 for later use */
    movsd %xmm3, %xmm4
    unpcklpd %xmm4, %xmm4   /* xmm4 = [beta, beta] */
    
    /* Broadcast alpha to xmm5 */
    movsd %xmm2, %xmm5
    unpcklpd %xmm5, %xmm5   /* xmm5 = [alpha, alpha] */
    
    xor %r10, %r10          /* r10 = i = 0 */
    
.L_i_loop:
    cmp %r12, %r10
    jge .L_i_done
    
    /* Multiply C row by beta */
    xor %r11, %r11          /* r11 = j = 0 */
.L_beta_loop:
    cmp %r13, %r11
    jge .L_beta_done
    
    /* Process up to 2 elements at a time */
    mov %r13, %rax
    sub %r11, %rax          /* remaining elements */
    cmp $2, %rax
    jl .L_beta_single
    
    /* Load 2 doubles from C[i*nj + j] and multiply by beta */
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movupd (%r15,%rax,8), %xmm0
    mulpd %xmm4, %xmm0
    movupd %xmm0, (%r15,%rax,8)
    
    add $2, %r11
    jmp .L_beta_loop
    
.L_beta_single:
    cmp %r13, %r11
    jge .L_beta_done
    
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r11
    jmp .L_beta_loop
    
.L_beta_done:
    /* Inner k-j loops */
    xor %r9, %r9            /* r9 = k = 0 */
    
.L_k_loop:
    cmp %r14, %r9
    jge .L_k_done
    
    /* Load A[i*nk + k] */
    mov %r10, %rax
    imul %r14, %rax
    add %r9, %rax
    movsd (%rbx,%rax,8), %xmm6  /* xmm6 = A[i*nk + k] */
    
    /* Multiply by alpha */
    mulsd %xmm2, %xmm6      /* xmm6 = alpha * A[i*nk + k] */
    
    /* Broadcast to xmm7 for paired operations */
    movsd %xmm6, %xmm7
    unpcklpd %xmm7, %xmm7   /* xmm7 = [alpha*A[i*nk+k], alpha*A[i*nk+k]] */
    
    xor %r11, %r11          /* r11 = j = 0 */
    
.L_j_loop:
    cmp %r13, %r11
    jge .L_j_done
    
    /* Process up to 2 elements at a time */
    mov %r13, %rax
    sub %r11, %rax
    cmp $2, %rax
    jl .L_j_single
    
    /* C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j] (2 elements) */
    mov %r9, %rax
    imul %r13, %rax
    add %r11, %rax
    movupd (%rcx,%rax,8), %xmm0  /* Load B[k*nj + j:j+1] */
    
    mulpd %xmm7, %xmm0      /* Multiply by alpha*A[i*nk+k] */
    
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movupd (%r15,%rax,8), %xmm1
    addpd %xmm0, %xmm1
    movupd %xmm1, (%r15,%rax,8)
    
    add $2, %r11
    jmp .L_j_loop
    
.L_j_single:
    cmp %r13, %r11
    jge .L_j_done
    
    /* C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j] (1 element) */
    mov %r9, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%rcx,%rax,8), %xmm0
    
    mulsd %xmm6, %xmm0
    
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_done:
    inc %r9
    jmp .L_k_loop
    
.L_k_done:
    inc %r10
    jmp .L_i_loop
    
.L_i_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
