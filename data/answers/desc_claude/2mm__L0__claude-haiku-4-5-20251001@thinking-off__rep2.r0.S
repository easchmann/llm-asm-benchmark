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
 * r10 = B (on stack at rsp+8)
 * r11 = C (on stack at rsp+16)
 * rax = D (on stack at rsp+24)
 */

mm2:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Save arguments on stack */
    mov %r10, -8(%rbp)      /* B */
    mov %r11, -16(%rbp)     /* C */
    mov %rax, -24(%rbp)     /* D */
    
    movsd %xmm0, -32(%rbp)  /* alpha */
    movsd %xmm1, -40(%rbp)  /* beta */

    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl */
    /* r8 = tmp, r9 = A */
    
    xor %r12, %r12          /* i = 0 */
    
    /* First loop: compute tmp = alpha * A * B */
first_loop_i:
    cmp %r12, %rdi
    jle first_loop_end
    
    xor %r13, %r13          /* j = 0 */
    
first_loop_j:
    cmp %r13, %rsi
    jle first_loop_j_end
    
    /* tmp[i*nj + j] = 0 */
    xorpd %xmm2, %xmm2
    
    xor %r14, %r14          /* k = 0 */
    
first_loop_k:
    cmp %r14, %rdx
    jle first_loop_k_end
    
    /* A[i*nk + k] */
    mov %r12, %rax
    imul %rdx, %rax
    add %r14, %rax
    movsd (%r9,%rax,8), %xmm3
    
    /* B[k*nj + j] */
    mov %r14, %rax
    imul %rsi, %rax
    add %r13, %rax
    mov -8(%rbp), %r10      /* load B */
    movsd (%r10,%rax,8), %xmm4
    
    /* alpha */
    movsd -32(%rbp), %xmm5
    
    /* tmp[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j] */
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
    movsd %xmm2, (%r8,%rax,8)
    
    inc %r13
    jmp first_loop_j
    
first_loop_j_end:
    inc %r12
    jmp first_loop_i
    
first_loop_end:
    
    /* Second loop: D = beta*D + tmp*C */
    xor %r12, %r12          /* i = 0 */
    
second_loop_i:
    cmp %r12, %rdi
    jle second_loop_end
    
    xor %r13, %r13          /* j = 0 */
    
second_loop_j:
    cmp %r13, %rcx
    jle second_loop_j_end
    
    /* D[i*nl + j] */
    mov %r12, %rax
    imul %rcx, %rax
    add %r13, %rax
    mov -24(%rbp), %r11     /* load D */
    movsd (%r11,%rax,8), %xmm2
    
    /* D[i*nl + j] *= beta */
    movsd -40(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    xor %r14, %r14          /* k = 0 */
    
second_loop_k:
    cmp %r14, %rsi
    jle second_loop_k_end
    
    /* tmp[i*nj + k] */
    mov %r12, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r8,%rax,8), %xmm4
    
    /* C[k*nl + j] */
    mov %r14, %rax
    imul %rcx, %rax
    add %r13, %rax
    mov -16(%rbp), %r10     /* load C */
    movsd (%r10,%rax,8), %xmm5
    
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
    mov -24(%rbp), %r11     /* load D */
    movsd %xmm2, (%r11,%rax,8)
    
    inc %r13
    jmp second_loop_j
    
second_loop_j_end:
    inc %r12
    jmp second_loop_i
    
second_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret
