.globl gemm
.type gemm, @function

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
 *
 * System V AMD64 ABI calling convention:
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * xmm0 = alpha
 * xmm1 = beta
 * rcx = C
 * r8 = A
 * r9 = B
 *
 * C is ni x nj (row-major)
 * A is ni x nk (row-major)
 * B is nk x nj (row-major)
 *
 * C[i*nj + j] += alpha * (A[i*nk + k] * B[k*nj + j]) for all k
 */

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = ni */
    mov %rsi, %r13           /* r13 = nj */
    mov %rdx, %r14           /* r14 = nk */
    movsd %xmm0, -8(%rsp)    /* save alpha on stack */
    movsd %xmm1, -16(%rsp)   /* save beta on stack */
    mov %rcx, %r15           /* r15 = C */
    /* r8 = A, r9 = B already set */
    
    sub $16, %rsp
    
    xor %rbx, %rbx           /* rbx = i (loop counter) */
    
.loop_i:
    cmp %r12, %rbx
    jge .end_i
    
    xor %r10, %r10           /* r10 = j (loop counter) */
    
.loop_j:
    cmp %r13, %r10
    jge .end_j
    
    /* Compute C[i*nj + j] */
    /* First, compute the dot product: sum of A[i*nk + k] * B[k*nj + j] */
    
    pxor %xmm2, %xmm2        /* xmm2 = accumulator (initially 0) */
    xor %r11, %r11           /* r11 = k (loop counter) */
    
.loop_k:
    cmp %r14, %r11
    jge .end_k
    
    /* Load A[i*nk + k] */
    mov %rbx, %rax
    imul %r14, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r8, %rax), %xmm3
    
    /* Load B[k*nj + j] */
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r9, %rax), %xmm4
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_k
    
.end_k:
    /* xmm2 now contains the dot product */
    /* Scale by alpha */
    movsd -8(%rsp), %xmm0
    mulsd %xmm0, %xmm2
    
    /* Load C[i*nj + j] and scale by beta */
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r15, %rax), %xmm1
    
    movsd -16(%rsp), %xmm0
    mulsd %xmm0, %xmm1
    
    /* Add scaled product to scaled C value */
    addsd %xmm2, %xmm1
    
    /* Store back to C[i*nj + j] */
    movsd %xmm1, (%r15, %rax)
    
    inc %r10
    jmp .loop_j
    
.end_j:
    inc %rbx
    jmp .loop_i
    
.end_i:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemm, .-gemm
