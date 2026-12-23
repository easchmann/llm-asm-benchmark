/* x86-64 assembly implementation of atax function */

.globl atax
.text
atax:
    /* Arguments:
       rdi = m (number of rows)
       rsi = n (number of columns)
       rdx = A (pointer to m x n matrix, row-major)
       rcx = x (pointer to n elements)
       r8  = y (pointer to n elements, output)
       r9  = tmp (pointer to m elements, scratch)
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* r12 = m, r13 = n, r14 = A, r15 = x */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    /* r8 = y, r9 = tmp (already set) */
    
    /* Initialize y to zeros */
    xorpd %xmm0, %xmm0     /* xmm0 = 0.0 */
    xor %rbx, %rbx
    
.init_loop:
    cmp %r13, %rbx
    jge .init_done
    movsd %xmm0, (%r8, %rbx, 8)
    add $1, %rbx
    jmp .init_loop
    
.init_done:
    /* Main loop: for each row i */
    xor %rbx, %rbx          /* rbx = i (current row) */
    
.row_loop:
    cmp %r12, %rbx
    jge .row_loop_done
    
    /* Compute tmp[i] = sum of A[i][j] * x[j] for j=0..n-1 */
    xorpd %xmm0, %xmm0     /* accumulator for tmp[i] */
    xor %rax, %rax         /* rax = j (current column) */
    
.tmp_loop:
    cmp %r13, %rax
    jge .tmp_loop_done
    
    /* A[i][j] is at A + i*n*8 + j*8 = A + (i*n + j)*8 */
    mov %rbx, %rcx
    imul %r13, %rcx        /* rcx = i * n */
    add %rax, %rcx         /* rcx = i*n + j */
    movsd (%r14, %rcx, 8), %xmm1  /* xmm1 = A[i][j] */
    movsd (%r15, %rax, 8), %xmm2  /* xmm2 = x[j] */
    mulsd %xmm2, %xmm1     /* xmm1 = A[i][j] * x[j] */
    addsd %xmm1, %xmm0     /* accumulate */
    
    add $1, %rax
    jmp .tmp_loop
    
.tmp_loop_done:
    /* Store tmp[i] */
    movsd %xmm0, (%r9, %rbx, 8)
    
    /* Inner loop: for each column j, update y[j] += A[i][j] * tmp[i] */
    xor %rax, %rax         /* rax = j (current column) */
    
.col_loop:
    cmp %r13, %rax
    jge .col_loop_done
    
    /* A[i][j] is at A + (i*n + j)*8 */
    mov %rbx, %rcx
    imul %r13, %rcx        /* rcx = i * n */
    add %rax, %rcx         /* rcx = i*n + j */
    movsd (%r14, %rcx, 8), %xmm1  /* xmm1 = A[i][j] */
    movsd (%r9, %rbx, 8), %xmm2   /* xmm2 = tmp[i] */
    mulsd %xmm2, %xmm1     /* xmm1 = A[i][j] * tmp[i] */
    movsd (%r8, %rax, 8), %xmm2   /* xmm2 = y[j] */
    addsd %xmm1, %xmm2     /* xmm2 = y[j] + A[i][j] * tmp[i] */
    movsd %xmm2, (%r8, %rax, 8)   /* store back to y[j] */
    
    add $1, %rax
    jmp .col_loop
    
.col_loop_done:
    add $1, %rbx
    jmp .row_loop
    
.row_loop_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
