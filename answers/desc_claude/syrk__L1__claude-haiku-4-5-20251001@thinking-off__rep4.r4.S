.globl syrk
.text

/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * rdi = n
 * rsi = m
 * xmm0 = alpha
 * xmm1 = beta
 * r8 = C
 * r9 = A
 */

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* After 7 pushes (56 bytes), rsp is at (original_rsp - 56) mod 16
       Original rsp was 8 mod 16 (return addr), so now it's (8 - 56) = -48 = 0 mod 16. Good!
       But we need 0 mod 16 for XMM, so we don't need additional alignment.
    */
    
    /* Save floating point parameters */
    movsd %xmm0, -8(%rbp)       /* alpha at rbp-8 */
    movsd %xmm1, -16(%rbp)      /* beta at rbp-16 */
    
    /* Save integer parameters in registers */
    mov %rdi, %r12              /* r12 = n */
    mov %rsi, %r13              /* r13 = m */
    mov %r8, %r14               /* r14 = C */
    mov %r9, %r15               /* r15 = A */
    
    /* Check if n <= 0 */
    cmp $0, %r12
    jle .L_done
    
    /* Main loop: for i in [0, n) */
    xor %r10, %r10              /* r10 = i */
    
.L_i_loop:
    cmp %r12, %r10
    jge .L_done
    
    /* Inner loop: for j in [0, i] */
    xor %r11, %r11              /* r11 = j */
    
.L_j_loop:
    cmp %r10, %r11
    jg .L_next_i
    
    /* Compute C[i][j] offset: i * n + j */
    mov %r10, %rax
    imul %r12, %rax             /* rax = i * n */
    add %r11, %rax              /* rax = i * n + j */
    
    /* Load C[i][j] */
    movsd (%r14, %rax, 8), %xmm2
    
    /* Initialize sum to 0 */
    xorpd %xmm3, %xmm3
    
    /* Loop over k: for k in [0, m) */
    xor %rbx, %rbx              /* rbx = k */
    
.L_k_loop:
    cmp %r13, %rbx
    jge .L_k_done
    
    /* Load A[i][k]: index = i * m + k */
    mov %r10, %rcx
    imul %r13, %rcx
    add %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm4
    
    /* Load A[j][k]: index = j * m + k */
    mov %r11, %rcx
    imul %r13, %rcx
    add %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm5
    
    /* Multiply and accumulate */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rbx
    jmp .L_k_loop
    
.L_k_done:
    /* Load alpha and beta from stack */
    movsd -8(%rbp), %xmm0       /* xmm0 = alpha */
    movsd -16(%rbp), %xmm1      /* xmm1 = beta */
    
    /* Compute C[i][j] = beta * C[i][j] + alpha * sum */
    mulsd %xmm1, %xmm2          /* xmm2 = beta * C[i][j] */
    mulsd %xmm0, %xmm3          /* xmm3 = alpha * sum */
    addsd %xmm3, %xmm2          /* xmm2 = beta*C[i][j] + alpha*sum */
    
    /* Store back: C[i][j] offset = i * n + j */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd %xmm2, (%r14, %rax, 8)
    
    inc %r11
    jmp .L_j_loop
    
.L_next_i:
    inc %r10
    jmp .L_i_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
