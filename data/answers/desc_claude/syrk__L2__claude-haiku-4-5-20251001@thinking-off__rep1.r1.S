.globl syrk
.type syrk, @function

/*
 * syrk - Symmetric rank-k update
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * rdi = n
 * rsi = m
 * xmm0 = alpha (first float arg)
 * xmm1 = beta (second float arg)
 * rdx = C
 * rcx = A
 *
 * Compute: C = alpha * A * A^T + beta * C (lower triangle only)
 */

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = m */
    movsd %xmm0, %xmm14   /* xmm14 = alpha */
    movsd %xmm1, %xmm15   /* xmm15 = beta */
    mov %rdx, %r14        /* r14 = C */
    mov %rcx, %r15        /* r15 = A */
    
    /* Check if n <= 0 */
    cmp $0, %r12
    jle .Ldone
    
    /* Check if m <= 0 */
    cmp $0, %r13
    jle .Lzero_m
    
    xor %r10, %r10        /* r10 = i (row index) */
    
.Louter_loop:
    cmp %r12, %r10
    jge .Ldone
    
    xor %r11, %r11        /* r11 = j (column index) */
    
.Linner_loop:
    cmp %r10, %r11
    jg .Lnext_row
    
    /* Compute C[i*n+j] = alpha * (A[i,:] . A[j,:]) + beta * C[i*n+j] */
    /* where j <= i */
    
    /* Calculate dot product: A[i,:] . A[j,:] */
    xorpd %xmm0, %xmm0    /* xmm0 = sum (dot product) */
    
    xor %rax, %rax        /* rax = k (inner loop for dot product) */
    
.Ldot_loop:
    cmp %r13, %rax
    jge .Ldot_done
    
    /* Load A[i*m + k] */
    mov %r10, %rbx
    imul %r13, %rbx
    add %rax, %rbx
    movsd (%r15, %rbx, 8), %xmm1
    
    /* Load A[j*m + k] */
    mov %r11, %rbx
    imul %r13, %rbx
    add %rax, %rbx
    movsd (%r15, %rbx, 8), %xmm2
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .Ldot_loop
    
.Ldot_done:
    /* xmm0 = dot product = A[i,:] . A[j,:] */
    /* Multiply by alpha */
    mulsd %xmm14, %xmm0
    
    /* Load C[i*n+j] */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r14, %rax, 8), %xmm1
    
    /* Multiply C[i*n+j] by beta */
    mulsd %xmm15, %xmm1
    
    /* Add: result = alpha*dot + beta*C[i*n+j] */
    addsd %xmm1, %xmm0
    
    /* Store result back to C[i*n+j] */
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %r11
    jmp .Linner_loop
    
.Lnext_row:
    inc %r10
    jmp .Louter_loop
    
.Lzero_m:
    /* When m = 0, just scale C by beta */
    xor %r10, %r10        /* r10 = i */
    
.Lzero_outer:
    cmp %r12, %r10
    jge .Ldone
    
    xor %r11, %r11        /* r11 = j */
    
.Lzero_inner:
    cmp %r10, %r11
    jg .Lzero_next_row
    
    /* C[i*n+j] *= beta */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r14, %rax, 8), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %r11
    jmp .Lzero_inner
    
.Lzero_next_row:
    inc %r10
    jmp .Lzero_outer
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
