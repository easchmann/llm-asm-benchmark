.text
.globl bicg

/*
 * bicg(long m, long n, const double *A, double *s, double *q, const double *p, double *r)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = m
 *   rsi = n
 *   rdx = A (pointer)
 *   rcx = s (pointer)
 *   r8  = q (pointer)
 *   r9  = p (pointer)
 *   rsp+8 = r (pointer) [after return address]
 */

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $16, %rsp
    
    /* Save arguments in callee-saved or local space */
    mov %rdi, %r12           /* r12 = m */
    mov %rsi, %r13           /* r13 = n */
    mov %rdx, %r14           /* r14 = A */
    mov %rcx, %rbx           /* rbx = s */
    mov %r8, -8(%rbp)        /* local: q */
    mov %r9, -16(%rbp)       /* local: p */
    
    /* Get r from stack */
    mov 16(%rbp), %r10       /* r10 = r */
    
    /* Initialize s[0..m-1] = 0.0 */
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.init_s_loop:
    cmp %r12, %rcx
    jge .init_s_done
    
    movsd %xmm0, 0(%rbx, %rcx, 8)
    add $1, %rcx
    jmp .init_s_loop
    
.init_s_done:
    /* Main loop over rows i = 0..n-1 */
    xor %r11, %r11           /* r11 = i */
    
.outer_loop:
    cmp %r13, %r11
    jge .outer_loop_done
    
    /* q[i] = 0.0 */
    mov -8(%rbp), %rax       /* rax = q */
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax, %r11, 8)
    
    /* Inner loop over j = 0..m-1 */
    xor %rcx, %rcx           /* rcx = j */
    
.inner_loop:
    cmp %r12, %rcx
    jge .inner_loop_done
    
    /* Calculate A[i*m + j] offset */
    mov %r11, %rax
    imul %r12, %rax          /* rax = i*m */
    add %rcx, %rax           /* rax = i*m + j */
    
    /* Load A[i*m + j] */
    movsd 0(%r14, %rax, 8), %xmm1   /* xmm1 = A[i*m + j] */
    
    /* Load r[i] */
    movsd 0(%r10, %r11, 8), %xmm2   /* xmm2 = r[i] */
    
    /* s[j] += r[i] * A[i*m + j] */
    movsd 0(%rbx, %rcx, 8), %xmm3   /* xmm3 = s[j] */
    mulsd %xmm2, %xmm1              /* xmm1 = r[i] * A[i*m + j] */
    addsd %xmm1, %xmm3              /* xmm3 += r[i] * A[i*m + j] */
    movsd %xmm3, 0(%rbx, %rcx, 8)   /* s[j] = xmm3 */
    
    /* Load p[j] */
    mov -16(%rbp), %rax      /* rax = p */
    movsd 0(%rax, %rcx, 8), %xmm4   /* xmm4 = p[j] */
    
    /* q[i] += A[i*m + j] * p[j] */
    mov -8(%rbp), %rax       /* rax = q */
    movsd 0(%rax, %r11, 8), %xmm5   /* xmm5 = q[i] */
    mulsd %xmm4, %xmm1              /* xmm1 = A[i*m + j] * p[j] */
    addsd %xmm1, %xmm5              /* xmm5 += A[i*m + j] * p[j] */
    movsd %xmm5, 0(%rax, %r11, 8)   /* q[i] = xmm5 */
    
    add $1, %rcx
    jmp .inner_loop
    
.inner_loop_done:
    add $1, %r11
    jmp .outer_loop
    
.outer_loop_done:
    add $16, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
