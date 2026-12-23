/* x86-64 assembly implementation of mvt function
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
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
    
    mov %rdi, %r12       /* r12 = n */
    mov %rsi, %r13       /* r13 = x1 */
    mov %rdx, %r14       /* r14 = x2 */
    mov %rcx, %r15       /* r15 = y_1 */
    mov %r8, %rbx        /* rbx = y_2 */
    mov %r9, %r10        /* r10 = A */
    
    /* x1 = x1 + A * y_1 */
    xor %r11, %r11       /* r11 = i */
    
.loop1_i:
    cmp %r11, %r12
    jge .loop1_done
    
    movsd (%r13, %r11, 8), %xmm0   /* xmm0 = x1[i] */
    xorpd %xmm1, %xmm1              /* xmm1 = 0.0 (accumulator) */
    
    xor %rax, %rax       /* rax = j */
    
.loop1_j:
    cmp %rax, %r12
    jge .loop1_j_done
    
    /* Compute index: i*n + j */
    mov %r11, %rcx
    imul %r12, %rcx
    add %rax, %rcx
    
    movsd (%r10, %rcx, 8), %xmm2   /* xmm2 = A[i*n+j] */
    movsd (%r15, %rax, 8), %xmm3   /* xmm3 = y_1[j] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rax
    jmp .loop1_j
    
.loop1_j_done:
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %r11, 8)
    inc %r11
    jmp .loop1_i
    
.loop1_done:
    
    /* x2 = x2 + A^T * y_2 */
    xor %r11, %r11       /* r11 = i */
    
.loop2_i:
    cmp %r11, %r12
    jge .loop2_done
    
    movsd (%r14, %r11, 8), %xmm0   /* xmm0 = x2[i] */
    xorpd %xmm1, %xmm1              /* xmm1 = 0.0 (accumulator) */
    
    xor %rax, %rax       /* rax = j */
    
.loop2_j:
    cmp %rax, %r12
    jge .loop2_j_done
    
    /* Compute index: j*n + i (transpose) */
    mov %rax, %rcx
    imul %r12, %rcx
    add %r11, %rcx
    
    movsd (%r10, %rcx, 8), %xmm2   /* xmm2 = A[j*n+i] */
    movsd (%rbx, %rax, 8), %xmm3   /* xmm3 = y_2[j] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rax
    jmp .loop2_j
    
.loop2_j_done:
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %r11, 8)
    inc %r11
    jmp .loop2_i
    
.loop2_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mvt, .-mvt
