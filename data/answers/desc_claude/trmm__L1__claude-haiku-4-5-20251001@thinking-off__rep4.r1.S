.globl trmm
.text

/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments in non-volatile registers */
    mov %rdi, %r12        /* m */
    mov %rsi, %r13        /* n */
    mov %rdx, %r14        /* A */
    mov %rcx, %r15        /* B */
    movsd %xmm0, %xmm15   /* alpha in xmm15 (non-volatile) */
    
    /* Check if m <= 0 or n <= 0 */
    cmp $1, %r12
    jl .Ldone
    cmp $1, %r13
    jl .Ldone
    
    xor %r8, %r8          /* i = 0 */
    
.Louter_i:
    cmp %r8, %r12
    jge .Ldone
    
    xor %r9, %r9          /* j = 0 */
    
.Louter_j:
    cmp %r9, %r13
    jge .Lnext_i
    
    /* Compute sum for B[i][j] */
    xorpd %xmm1, %xmm1    /* sum = 0 */
    
    mov %r8, %r10
    add $1, %r10          /* k = i + 1 */
    
.Linner_k:
    cmp %r10, %r12
    jge .Lsum_done
    
    /* A[k][i] is at A + (k*m + i)*8 */
    mov %r10, %rax
    imul %r12, %rax       /* rax = k*m */
    add %r8, %rax         /* rax = k*m + i */
    movsd (%r14, %rax, 8), %xmm2  /* A[k][i] */
    
    /* B[k][j] is at B + (k*n + j)*8 */
    mov %r10, %rax
    imul %r13, %rax       /* rax = k*n */
    add %r9, %rax         /* rax = k*n + j */
    movsd (%r15, %rax, 8), %xmm3  /* B[k][j] */
    
    /* sum += A[k][i] * B[k][j] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %r10
    jmp .Linner_k
    
.Lsum_done:
    /* B[i][j] is at B + (i*n + j)*8 */
    mov %r8, %rax
    imul %r13, %rax       /* rax = i*n */
    add %r9, %rax         /* rax = i*n + j */
    
    /* Load B[i][j] */
    movsd (%r15, %rax, 8), %xmm2
    
    /* B[i][j] = alpha * (B[i][j] + sum) */
    addsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    
    /* Store B[i][j] */
    movsd %xmm2, (%r15, %rax, 8)
    
    add $1, %r9
    jmp .Louter_j
    
.Lnext_i:
    add $1, %r8
    jmp .Louter_i
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
