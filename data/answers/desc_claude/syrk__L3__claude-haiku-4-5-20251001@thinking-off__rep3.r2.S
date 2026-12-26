.globl syrk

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
    sub $8, %rsp          /* 8 bytes to align stack to 16 bytes */
    
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = m */
    mov %r8, %r14         /* r14 = C */
    mov %r9, %r15         /* r15 = A */
    
    /* xmm0 = alpha, xmm1 = beta - save to xmm2 and xmm3 */
    movapd %xmm0, %xmm2   /* xmm2 = alpha */
    movapd %xmm1, %xmm3   /* xmm3 = beta */
    
    xor %r10, %r10        /* i = 0 */
    
loop_i:
    cmp %r12, %r10
    jge done
    
    xor %r11, %r11        /* j = 0 */
    
loop_j:
    cmp %r10, %r11
    jg next_i             /* only process j <= i */
    
    /* Compute C[i*n+j] = alpha * sum(A[i*m+k] * A[j*m+k] for k in 0..m-1) + beta * C[i*n+j] */
    
    xorpd %xmm4, %xmm4    /* accumulator = 0 */
    
    xor %rbx, %rbx        /* k = 0 */
    
loop_k:
    cmp %r13, %rbx
    jge end_k
    
    /* Calculate index i*m+k for A */
    mov %r10, %rax
    imul %r13, %rax       /* rax = i*m */
    add %rbx, %rax        /* rax = i*m+k */
    
    /* Load A[i*m+k] */
    movsd (%r15,%rax,8), %xmm5
    
    /* Calculate index j*m+k for A */
    mov %r11, %rax
    imul %r13, %rax       /* rax = j*m */
    add %rbx, %rax        /* rax = j*m+k */
    
    /* Load A[j*m+k] */
    movsd (%r15,%rax,8), %xmm6
    
    /* Multiply and accumulate */
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %rbx
    jmp loop_k
    
end_k:
    /* xmm4 now contains sum(A[i*m+k] * A[j*m+k]) */
    
    /* Multiply by alpha */
    mulsd %xmm2, %xmm4
    
    /* Add beta * C[i*n+j] */
    mov %r10, %rax
    imul %r12, %rax       /* i*n */
    add %r11, %rax        /* i*n+j */
    
    movsd (%r14,%rax,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    
    /* Store result back to C[i*n+j] */
    movsd %xmm4, (%r14,%rax,8)
    
    inc %r11
    jmp loop_j
    
next_i:
    inc %r10
    jmp loop_i
    
done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
