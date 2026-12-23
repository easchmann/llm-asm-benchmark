.globl mm2
.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    /* Save alpha and beta in xmm registers is not reliable, use stack */
    movsd %xmm0, -8(%rbp)    /* alpha at -8 from saved rbp */
    movsd %xmm1, -16(%rbp)   /* beta at -16 from saved rbp */
    
    /* Arguments in registers:
     * rdi = ni
     * rsi = nj
     * rdx = nk
     * rcx = nl
     * xmm0 = alpha
     * xmm1 = beta
     * r8 = tmp
     * r9 = A
     * rsp+8 (after pushes) = B
     * rsp+16 = C
     * rsp+24 = D
     */
    
    mov 56(%rbp), %r10       /* B from stack */
    mov 64(%rbp), %r11       /* C from stack */
    mov 72(%rbp), %r12       /* D from stack */
    
    /* Use rax, r13, r14, r15 for loop counters */
    xor %r13, %r13          /* i = 0 */
    
first_loop_i:
    cmp %rdi, %r13
    jge first_loop_end
    
    xor %r14, %r14          /* j = 0 */
    
first_loop_j:
    cmp %rsi, %r14
    jge first_loop_j_end
    
    /* tmp[i*nj + j] = 0 */
    xorpd %xmm2, %xmm2
    
    xor %r15, %r15          /* k = 0 */
    
first_loop_k:
    cmp %rdx, %r15
    jge first_loop_k_end
    
    /* A[i*nk + k] */
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9,%rax,8), %xmm3
    
    /* B[k*nj + j] */
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10,%rax,8), %xmm4
    
    /* alpha * A[i*nk + k] * B[k*nj + j] */
    movsd -8(%rbp), %xmm5
    mulsd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp first_loop_k
    
first_loop_k_end:
    /* Store tmp[i*nj + j] */
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8,%rax,8)
    
    inc %r14
    jmp first_loop_j
    
first_loop_j_end:
    inc %r13
    jmp first_loop_i
    
first_loop_end:
    
    /* Second loop: D = beta*D + tmp*C */
    xor %r13, %r13          /* i = 0 */
    
second_loop_i:
    cmp %rdi, %r13
    jge second_loop_end
    
    xor %r14, %r14          /* j = 0 */
    
second_loop_j:
    cmp %rcx, %r14
    jge second_loop_j_end
    
    /* D[i*nl + j] */
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12,%rax,8), %xmm2
    
    /* D[i*nl + j] *= beta */
    movsd -16(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    xor %r15, %r15          /* k = 0 */
    
second_loop_k:
    cmp %rsi, %r15
    jge second_loop_k_end
    
    /* tmp[i*nj + k] */
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8,%rax,8), %xmm4
    
    /* C[k*nl + j] */
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11,%rax,8), %xmm5
    
    /* D[i*nl + j] += tmp[i*nj + k] * C[k*nl + j] */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    inc %r15
    jmp second_loop_k
    
second_loop_k_end:
    /* Store D[i*nl + j] */
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm2, (%r12,%rax,8)
    
    inc %r14
    jmp second_loop_j
    
second_loop_j_end:
    inc %r13
    jmp second_loop_i
    
second_loop_end:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
