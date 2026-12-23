.text
.globl bicg

/*
 * bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = m
 *   rsi = n
 *   rdx = A (pointer)
 *   rcx = s (pointer)
 *   r8  = q (pointer)
 *   r9  = p (pointer)
 *   rsp+8 = r (pointer)
 */

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = m */
    mov %rsi, %r13           /* r13 = n */
    mov %rdx, %r14           /* r14 = A */
    mov %rcx, %r15           /* r15 = s */
    mov %r8, %rbx            /* rbx = q */
    mov %r9, %rax            /* rax = p */
    mov 56(%rbp), %r10       /* r10 = r */
    
    /* Save p and r pointers on stack */
    mov %rax, -40(%rbp)      /* save p */
    mov %r10, -48(%rbp)      /* save r */
    
    /* Initialize s[0..m-1] = 0.0 */
    xorpd %xmm0, %xmm0
    mov $0, %rcx
    
.init_s_loop:
    cmp %r12, %rcx
    jge .init_s_done
    
    movsd %xmm0, 0(%r15, %rcx, 8)
    add $1, %rcx
    jmp .init_s_loop
    
.init_s_done:
    /* Main loop over rows i = 0..n-1 */
    mov $0, %r11             /* r11 = i */
    
.outer_loop:
    cmp %r13, %r11
    jge .outer_loop_done
    
    /* q[i] = 0.0 */
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rbx, %r11, 8)
    
    /* Inner loop over j = 0..m-1 */
    mov $0, %rcx             /* rcx = j */
    
.inner_loop:
    cmp %r12, %rcx
    jge .inner_loop_done
    
    /* Load A[i*m + j] */
    mov %r11, %rax
    imul %r12, %rax          /* rax = i*m */
    add %rcx, %rax           /* rax = i*m + j */
    movsd 0(%r14, %rax, 8), %xmm1   /* xmm1 = A[i*m + j] */
    
    /* Load r[i] */
    movsd 0(%r10, %r11, 8), %xmm2   /* xmm2 = r[i] */
    
    /* s[j] += r[i] * A[i*m + j] */
    movsd 0(%r15, %rcx, 8), %xmm3   /* xmm3 = s[j] */
    mulsd %xmm2, %xmm1              /* xmm1 = r[i] * A[i*m + j] */
    addsd %xmm1, %xmm3              /* xmm3 += r[i] * A[i*m + j] */
    movsd %xmm3, 0(%r15, %rcx, 8)   /* s[j] = xmm3 */
    
    /* Load p[j] */
    mov -40(%rbp), %rax      /* rax = p */
    movsd 0(%rax, %rcx, 8), %xmm4   /* xmm4 = p[j] */
    
    /* Load A[i*m + j] again */
    mov %r11, %rax
    imul %r12, %rax
    add %rcx, %rax
    movsd 0(%r14, %rax, 8), %xmm5   /* xmm5 = A[i*m + j] */
    
    /* q[i] += A[i*m + j] * p[j] */
    movsd 0(%rbx, %r11, 8), %xmm6   /* xmm6 = q[i] */
    mulsd %xmm4, %xmm5              /* xmm5 = A[i*m + j] * p[j] */
    addsd %xmm5, %xmm6              /* xmm6 += A[i*m + j] * p[j] */
    movsd %xmm6, 0(%rbx, %r11, 8)   /* q[i] = xmm6 */
    
    add $1, %rcx
    jmp .inner_loop
    
.inner_loop_done:
    add $1, %r11
    jmp .outer_loop
    
.outer_loop_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
