.globl mvt

mvt:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save parameters */
    mov %rdi, %r12      /* r12 = n */
    mov %rsi, %r13     /* r13 = x1 */
    mov %rdx, %r14     /* r14 = x2 */
    mov %rcx, %r15     /* r15 = y_1 */
    /* y_2 in r8, A in r9 */
    
    /* Part 1: x1 += A * y_1 */
    xor %r11d, %r11d   /* i = 0 */
    
.loop_rows:
    cmp %r11d, %r12d
    jle .part2
    
    vxorpd %xmm0, %xmm0, %xmm0  /* sum = 0 */
    xor %r10d, %r10d            /* j = 0 */
    
.loop_cols_1:
    cmp %r10d, %r12d
    jle .row_end_1
    
    /* A[i*n + j] * y_1[j] */
    mov %r11d, %eax
    imul %r12d, %eax
    add %r10d, %eax
    vmovsd (%r9,%rax,8), %xmm1
    vmovsd (%r15,%r10,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r10d
    jmp .loop_cols_1
    
.row_end_1:
    vaddsd (%r13,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%r11,8)
    inc %r11d
    jmp .loop_rows
    
.part2:
    /* Part 2: x2 += A^T * y_2 */
    xor %r11d, %r11d   /* j = 0 */
    
.loop_cols_2:
    cmp %r11d, %r12d
    jle .done
    
    vxorpd %xmm0, %xmm0, %xmm0  /* sum = 0 */
    xor %r10d, %r10d            /* i = 0 */
    
.loop_rows_2:
    cmp %r10d, %r12d
    jle .col_end_2
    
    /* A[i*n + j] * y_2[i] */
    mov %r10d, %eax
    imul %r12d, %eax
    add %r11d, %eax
    vmovsd (%r9,%rax,8), %xmm1
    vmovsd (%r8,%r10,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r10d
    jmp .loop_rows_2
    
.col_end_2:
    vaddsd (%r14,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r11,8)
    inc %r11d
    jmp .loop_cols_2
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
