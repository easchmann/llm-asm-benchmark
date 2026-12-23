.globl trmm
.type trmm, @function

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Save arguments */
    mov %rdi, %r12      /* m */
    mov %rsi, %r13      /* n */
    movsd %xmm0, -8(%rbp)  /* alpha on stack */
    mov %rcx, %r14      /* A */
    mov %r8, %r15       /* B */
    
    /* Check if m or n is 0 */
    test %r12, %r12
    jle .Ldone
    test %r13, %r13
    jle .Ldone
    
    /* Process each column j of B */
    xor %r10, %r10      /* j = 0 (column index) */
    
.Lcol_loop:
    cmp %r13, %r10
    jge .Ldone
    
    /* Process column j of B from top to bottom */
    xor %r11, %r11      /* i = 0 */
    
.Lrow_loop:
    cmp %r12, %r11
    jge .Lnext_col
    
    /* Compute B[i,j] = alpha * B[i,j] + alpha * sum(A[k,i] * B[k,j] for k=i+1..m-1)
     * Index of B[i,j] = i*n + j
     */
    mov %r11, %rax
    imul %r13, %rax     /* rax = i*n */
    add %r10, %rax      /* rax = i*n + j */
    
    movsd (%r15,%rax,8), %xmm1  /* xmm1 = B[i,j] */
    movsd -8(%rbp), %xmm0       /* xmm0 = alpha */
    mulsd %xmm0, %xmm1          /* xmm1 = alpha * B[i,j] */
    
    /* Sum loop: for k = i+1 to m-1 */
    mov %r11, %rbx
    inc %rbx             /* k = i+1 */
    
.Lsum_loop:
    cmp %r12, %rbx
    jge .Lsum_done
    
    /* A[k,i] is at index k*m + i (row-major) */
    mov %rbx, %rax
    imul %r12, %rax     /* rax = k*m */
    add %r11, %rax      /* rax = k*m + i */
    
    movsd (%r14,%rax,8), %xmm2  /* xmm2 = A[k,i] */
    
    /* B[k,j] is at index k*n + j */
    mov %rbx, %rax
    imul %r13, %rax     /* rax = k*n */
    add %r10, %rax      /* rax = k*n + j */
    
    movsd (%r15,%rax,8), %xmm3  /* xmm3 = B[k,j] */
    mulsd %xmm2, %xmm3          /* xmm3 = A[k,i] * B[k,j] */
    movsd -8(%rbp), %xmm4       /* xmm4 = alpha */
    mulsd %xmm4, %xmm3          /* xmm3 = alpha * A[k,i] * B[k,j] */
    addsd %xmm3, %xmm1          /* xmm1 += alpha * A[k,i] * B[k,j] */
    
    inc %rbx
    jmp .Lsum_loop
    
.Lsum_done:
    /* Store B[i,j] = xmm1 */
    mov %r11, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r11
    jmp .Lrow_loop
    
.Lnext_col:
    inc %r10
    jmp .Lcol_loop
    
.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
