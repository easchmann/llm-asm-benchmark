/* x86-64 assembly implementation of mvt function
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = n
 * rsi = x1
 * rdx = x2
 * rcx = y_1
 * r8  = y_2
 * r9  = A
 */

.globl mvt
.type mvt, @function

mvt:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12       /* r12 = n */
    mov %rsi, %r13       /* r13 = x1 */
    mov %rdx, %r14       /* r14 = x2 */
    mov %rcx, %r15       /* r15 = y_1 */
    mov %r8, %rbx        /* rbx = y_2 */
    mov %r9, %r10        /* r10 = A */
    
    /* First: compute x1 = x1 + A * y_1
     * For each i: x1[i] += sum(A[i*n + j] * y_1[j]) for j = 0..n-1
     */
    
    xor %rax, %rax       /* i = 0 */
    
.loop1:
    cmp %rax, %r12
    jge .loop1_end
    
    /* Load x1[i] */
    movsd (%r13, %rax, 8), %xmm0
    
    /* Initialize accumulator */
    xorpd %xmm1, %xmm1
    
    /* Inner loop: j = 0..n-1 */
    xor %rcx, %rcx
    
.loop1_inner:
    cmp %rcx, %r12
    jge .loop1_inner_end
    
    /* Compute A[i*n + j] offset: i*n*8 + j*8 = (i*n + j)*8 */
    mov %rax, %rdx
    imul %r12, %rdx
    add %rcx, %rdx
    shl $3, %rdx
    
    /* Load A[i*n + j] */
    movsd (%r10, %rdx, 1), %xmm2
    
    /* Load y_1[j] */
    movsd (%r15, %rcx, 8), %xmm3
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp .loop1_inner
    
.loop1_inner_end:
    /* Add accumulated value to x1[i] */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %rax, 8)
    
    inc %rax
    jmp .loop1
    
.loop1_end:
    
    /* Second: compute x2 = x2 + A^T * y_2
     * For each i: x2[i] += sum(A[j*n + i] * y_2[j]) for j = 0..n-1
     */
    
    xor %rax, %rax       /* i = 0 */
    
.loop2:
    cmp %rax, %r12
    jge .loop2_end
    
    /* Load x2[i] */
    movsd (%r14, %rax, 8), %xmm0
    
    /* Initialize accumulator */
    xorpd %xmm1, %xmm1
    
    /* Inner loop: j = 0..n-1 */
    xor %rcx, %rcx
    
.loop2_inner:
    cmp %rcx, %r12
    jge .loop2_inner_end
    
    /* Compute A[j*n + i] offset: j*n*8 + i*8 = (j*n + i)*8 */
    mov %rcx, %rdx
    imul %r12, %rdx
    add %rax, %rdx
    shl $3, %rdx
    
    /* Load A[j*n + i] */
    movsd (%r10, %rdx, 1), %xmm2
    
    /* Load y_2[j] */
    movsd (%rbx, %rcx, 8), %xmm3
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rcx
    jmp .loop2_inner
    
.loop2_inner_end:
    /* Add accumulated value to x2[i] */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %rax
    jmp .loop2
    
.loop2_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mvt, .-mvt
