/* x86-64 assembly implementation of mvt function
   void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
   
   System V AMD64 ABI calling convention:
   rdi = n
   rsi = x1
   rdx = x2
   rcx = y_1
   r8  = y_2
   r9  = A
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
    
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .done
    
    /* First part: x1 = x1 + A * y_1
       For each i from 0 to n-1:
         x1[i] += sum(A[i*n + j] * y_1[j] for j in 0..n-1)
    */
    
    xor %r10, %r10              /* i = 0 */
    
.loop_i_1:
    cmp %r10, %rdi
    jle .start_loop_2
    
    /* Load x1[i] */
    movsd (%rsi, %r10, 8), %xmm0  /* xmm0 = x1[i] */
    
    xor %r11, %r11              /* j = 0 */
    xorpd %xmm1, %xmm1         /* xmm1 = sum accumulator */
    
.loop_j_1:
    cmp %r11, %rdi
    jle .end_loop_j_1
    
    /* Compute A[i*n + j] offset */
    mov %r10, %r12
    imul %rdi, %r12             /* r12 = i*n */
    add %r11, %r12              /* r12 = i*n + j */
    
    /* Load A[i*n + j] and y_1[j] */
    movsd (%r9, %r12, 8), %xmm2   /* xmm2 = A[i*n + j] */
    movsd (%rcx, %r11, 8), %xmm3  /* xmm3 = y_1[j] */
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .loop_j_1
    
.end_loop_j_1:
    /* Add accumulated sum to x1[i] */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %r10, 8)  /* x1[i] = x1[i] + sum */
    
    inc %r10
    jmp .loop_i_1
    
    /* Second part: x2 = x2 + A^T * y_2
       For each i from 0 to n-1:
         x2[i] += sum(A[j*n + i] * y_2[j] for j in 0..n-1)
    */
    
.start_loop_2:
    xor %r10, %r10              /* i = 0 */
    
.loop_i_2:
    cmp %r10, %rdi
    jle .done
    
    /* Load x2[i] */
    movsd (%rdx, %r10, 8), %xmm0  /* xmm0 = x2[i] */
    
    xor %r11, %r11              /* j = 0 */
    xorpd %xmm1, %xmm1         /* xmm1 = sum accumulator */
    
.loop_j_2:
    cmp %r11, %rdi
    jle .end_loop_j_2
    
    /* Compute A[j*n + i] offset for A^T */
    mov %r11, %r12
    imul %rdi, %r12             /* r12 = j*n */
    add %r10, %r12              /* r12 = j*n + i */
    
    /* Load A[j*n + i] (element of A^T) and y_2[j] */
    movsd (%r9, %r12, 8), %xmm2   /* xmm2 = A[j*n + i] */
    movsd (%r8, %r11, 8), %xmm3   /* xmm3 = y_2[j] */
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .loop_j_2
    
.end_loop_j_2:
    /* Add accumulated sum to x2[i] */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r10, 8)  /* x2[i] = x2[i] + sum */
    
    inc %r10
    jmp .loop_i_2
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
