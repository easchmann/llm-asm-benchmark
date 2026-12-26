.globl mm2
.type mm2, @function

/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
 *
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * rcx = nl
 * xmm0 = alpha
 * xmm1 = beta
 * r8  = tmp
 * r9  = A
 * rsp+8  = B
 * rsp+16 = C
 * rsp+24 = D
 */

mm2:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $56, %rsp
    
    /* Save arguments on stack */
    movsd %xmm0, -56(%rbp)   /* alpha */
    movsd %xmm1, -48(%rbp)   /* beta */
    mov %r8, -40(%rbp)       /* tmp */
    mov %r9, -32(%rbp)       /* A */
    mov 16(%rbp), %r10       /* B from stack */
    mov %r10, -24(%rbp)
    mov 24(%rbp), %r11       /* C from stack */
    mov %r11, -16(%rbp)
    mov 32(%rbp), %r12       /* D from stack */
    mov %r12, -8(%rbp)
    
    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl */
    
    xor %r12, %r12          /* i = 0 */
    
    /* First loop: compute tmp = alpha * A * B */
first_loop_i:
    cmp %rdi, %r12
    jge first_loop_end
    
    xor %r13, %r13          /* j = 0 */
    
first_loop_j:
    cmp %rsi, %r13
    jge first_loop_j_end
    
    /* tmp[i*nj + j] = 0 */
    xorpd %xmm2, %xmm2
    
    xor %r14, %r14          /* k = 0 */
    
first_loop_k:
    cmp %rdx, %r14
    jge first_loop_k_end
    
    /* A[i*nk + k] */
    mov %r12, %rax
    imul %rdx, %rax
    add %r14, %rax
    mov -32(%rbp), %r10
    movsd (%r10,%rax,8), %xmm3
    
    /* B[k*nj + j] */
    mov %r14, %rax
    imul %rsi, %rax
    add %r13, %rax
    mov -24(%rbp), %r11
    movsd (%r11,%rax,8), %xmm4
    
    /* alpha * A[i*nk + k] * B[k*nj + j] */
    movsd -56(%rbp), %xmm5
    mulsd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r14
    jmp first_loop_k
    
first_loop_k_end:
    /* Store tmp[i*nj + j] */
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    mov -40(%rbp), %r10
    movsd %xmm2, (%r10,%rax,8)
    
    inc %r13
    jmp first_loop_j
    
first_loop_j_end:
    inc %r12
    jmp first_loop_i
    
first_loop_end:
    
    /* Second loop: D = beta*D + tmp*C */
    xor %r12, %r12          /* i = 0 */
    
second_loop_i:
    cmp %rdi, %r12
    jge second_loop_end
    
    xor %r13, %r13          /* j = 0 */
    
second_loop_j:
    cmp %rcx, %r13
    jge second_loop_j_end
    
    /* D[i*nl + j] */
    mov %r12, %rax
    imul %rcx, %rax
    add %r13, %rax
    mov -8(%rbp), %r10
    movsd (%r10,%rax,8), %xmm2
    
    /* D[i*nl + j] *= beta */
    movsd -48(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    xor %r14, %r14          /* k = 0 */
    
second_loop_k:
    cmp %rsi, %r14
    jge second_loop_k_end
    
    /* tmp[i*nj + k] */
    mov %r12, %rax
    imul %rsi, %rax
    add %r14, %rax
    mov -40(%rbp), %r10
    movsd (%r10,%rax,8), %xmm4
    
    /* C[k*nl + j] */
    mov %r14, %rax
    imul %rcx, %rax
    add %r13, %rax
    mov -16(%rbp), %r11
    movsd (%r11,%rax,8), %xmm5
    
    /* D[i*nl + j] += tmp[i*nj + k] * C[k*nl + j] */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    inc %r14
    jmp second_loop_k
    
second_loop_k_end:
    /* Store D[i*nl + j] */
    mov %r12, %rax
    imul %rcx, %rax
    add %r13, %rax
    mov -8(%rbp), %r10
    movsd %xmm2, (%r10,%rax,8)
    
    inc %r13
    jmp second_loop_j
    
second_loop_j_end:
    inc %r12
    jmp second_loop_i
    
second_loop_end:
    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
