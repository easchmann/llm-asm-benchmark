.globl mvt
.type mvt, @function

/*
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 * 
 * Arguments (System V x86-64 calling convention):
 * rdi = n
 * rsi = x1
 * rdx = x2
 * rcx = y_1
 * r8  = y_2
 * r9  = A
 */

mvt:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments in callee-saved registers */
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = x1 */
    mov %rdx, %r14          /* r14 = x2 */
    mov %rcx, %r15          /* r15 = y_1 */
    
    /* rcx and r8 already have y_1 and y_2, but we'll use r8 later */
    mov %r8, %rbx           /* rbx = y_2 */
    mov %r9, %r10           /* r10 = A */
    
    /* First loop: x1[i] += sum_j(A[i*n + j] * y_1[j]) */
    xor %r11, %r11          /* r11 = i (row index) */
    
loop_i_x1:
    cmp %r11, %r12
    jle done_x1
    
    /* Load x1[i] */
    movsd (%r13, %r11, 8), %xmm0   /* xmm0 = x1[i] */
    xorpd %xmm1, %xmm1             /* xmm1 = 0.0 (accumulator) */
    
    /* Inner loop: sum over j */
    xor %r8, %r8            /* r8 = j (column index) */
    
loop_j_x1:
    cmp %r8, %r12
    jle done_j_x1
    
    /* Calculate A[i*n + j] address: r10 + (i*n + j)*8 */
    mov %r11, %rax
    imul %r12, %rax
    add %r8, %rax
    shl $3, %rax
    
    /* Load A[i*n + j] and y_1[j] */
    movsd (%r10, %rax), %xmm2      /* xmm2 = A[i*n + j] */
    movsd (%r15, %r8, 8), %xmm3    /* xmm3 = y_1[j] */
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r8
    jmp loop_j_x1
    
done_j_x1:
    /* Add accumulated sum to x1[i] */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %r11, 8)   /* x1[i] = x1[i] + sum */
    
    inc %r11
    jmp loop_i_x1
    
done_x1:
    /* Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j]) */
    xor %r11, %r11          /* r11 = i (column index) */
    
loop_i_x2:
    cmp %r11, %r12
    jle done_x2
    
    /* Load x2[i] */
    movsd (%r14, %r11, 8), %xmm0   /* xmm0 = x2[i] */
    xorpd %xmm1, %xmm1             /* xmm1 = 0.0 (accumulator) */
    
    /* Inner loop: sum over j (rows) */
    xor %r8, %r8            /* r8 = j (row index) */
    
loop_j_x2:
    cmp %r8, %r12
    jle done_j_x2
    
    /* Calculate A[j*n + i] address: r10 + (j*n + i)*8 */
    mov %r8, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    
    /* Load A[j*n + i] and y_2[j] */
    movsd (%r10, %rax), %xmm2      /* xmm2 = A[j*n + i] */
    movsd (%rbx, %r8, 8), %xmm3    /* xmm3 = y_2[j] */
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r8
    jmp loop_j_x2
    
done_j_x2:
    /* Add accumulated sum to x2[i] */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %r11, 8)   /* x2[i] = x2[i] + sum */
    
    inc %r11
    jmp loop_i_x2
    
done_x2:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
