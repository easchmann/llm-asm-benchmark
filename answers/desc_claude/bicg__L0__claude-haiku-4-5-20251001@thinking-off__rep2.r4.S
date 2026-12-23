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
 *   rsp+8 = r (pointer) [at function entry, after return address]
 */

bicg:
    push %rbp
    mov %rsp, %rbp
    
    /* Save callee-saved registers */
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Now rsp is 16-byte aligned (return addr + rbp + 4 regs = 8+8+32 = 48 bytes) */
    sub $8, %rsp
    
    /* Save arguments in registers */
    mov %rdi, %rax            /* rax = m */
    mov %rsi, %r10            /* r10 = n */
    mov %rdx, %r11            /* r11 = A */
    /* Don't clobber rcx, it's callee-saved in our usage */
    mov %r8, %r12             /* r12 = q */
    mov %r9, %r13             /* r13 = p */
    mov 16(%rbp), %r14        /* r14 = r (7th argument) */
    /* rcx = s is saved separately */
    mov %rcx, %r15            /* r15 = s */
    
    /* Initialize s[0..m-1] = 0.0 */
    xorpd %xmm0, %xmm0
    xor %r8, %r8              /* r8 = loop counter for init */
    
.init_s_loop:
    cmp %rax, %r8
    jge .init_s_done
    
    movsd %xmm0, 0(%r15, %r8, 8)
    add $1, %r8
    jmp .init_s_loop
    
.init_s_done:
    /* Main loop over rows i = 0..n-1 */
    xor %r8, %r8              /* r8 = i */
    
.outer_loop:
    cmp %r10, %r8
    jge .outer_loop_done
    
    /* q[i] = 0.0 */
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r12, %r8, 8)
    
    /* Inner loop over j = 0..m-1 */
    xor %rcx, %rcx            /* rcx = j */
    
.inner_loop:
    cmp %rax, %rcx
    jge .inner_loop_done
    
    /* Calculate A[i*m + j] offset */
    mov %r8, %rdx
    imul %rax, %rdx           /* rdx = i*m */
    add %rcx, %rdx            /* rdx = i*m + j */
    
    /* Load A[i*m + j] */
    movsd 0(%r11, %rdx, 8), %xmm1   /* xmm1 = A[i*m + j] */
    
    /* Load r[i] */
    movsd 0(%r14, %r8, 8), %xmm2    /* xmm2 = r[i] */
    
    /* s[j] += r[i] * A[i*m + j] */
    movsd 0(%r15, %rcx, 8), %xmm3   /* xmm3 = s[j] */
    movsd %xmm1, %xmm4              /* xmm4 = A[i*m + j] (preserve for next use) */
    mulsd %xmm2, %xmm1              /* xmm1 = r[i] * A[i*m + j] */
    addsd %xmm1, %xmm3              /* xmm3 += xmm1 */
    movsd %xmm3, 0(%r15, %rcx, 8)   /* s[j] = xmm3 */
    
    /* Load p[j] */
    movsd 0(%r13, %rcx, 8), %xmm5   /* xmm5 = p[j] */
    
    /* q[i] += A[i*m + j] * p[j] */
    movsd 0(%r12, %r8, 8), %xmm6    /* xmm6 = q[i] */
    mulsd %xmm5, %xmm4              /* xmm4 = A[i*m + j] * p[j] */
    addsd %xmm4, %xmm6              /* xmm6 += xmm4 */
    movsd %xmm6, 0(%r12, %r8, 8)    /* q[i] = xmm6 */
    
    add $1, %rcx
    jmp .inner_loop
    
.inner_loop_done:
    add $1, %r8
    jmp .outer_loop
    
.outer_loop_done:
    add $8, %rsp
    
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
    pop %rbp
    ret
