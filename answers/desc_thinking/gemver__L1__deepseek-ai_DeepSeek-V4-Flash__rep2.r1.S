/* gemver.S */
.globl gemver

.text

/* 
void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
*/

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save original argument values that we'll overwrite */
    movq    %rdi, %r15        /* n */
    movq    %rsi, %r14        /* A */
    movq    %rdx, %r13        /* u1 */
    movq    %rcx, %r12        /* v1 */
    movq    %r8,  %rbx        /* u2 */
    movq    %r9,  %r10        /* v2 */
    
    /* Load remaining arguments from stack */
    movq    16(%rbp), %r9     /* w */
    movq    24(%rbp), %r8     /* x */
    movq    32(%rbp), %rcx    /* y */
    movq    40(%rbp), %rdx    /* z */
    
    /* Save alpha and beta */
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)
    
    /* Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    xorq    %r11, %r11        /* i = 0 */
.Lloop1_i:
    cmpq    %r15, %r11
    jge     .Lend1_i
    
    /* Compute base address for row i */
    movq    %r11, %rax
    imulq   %r15, %rax
    shlq    $3, %rax          /* multiply by 8 for double */
    leaq    (%r14,%rax), %rsi  /* row_base = A + i*n*8 */
    
    /* Load u1[i] and u2[i] */
    movsd   (%r13,%r11,8), %xmm2  /* u1[i] */
    movsd   (%rbx,%r11,8), %xmm3  /* u2[i] */
    
    xorq    %rax, %rax        /* j = 0 */
.Lloop1_j:
    cmpq    %r15, %rax
    jge     .Lend1_j
    
    /* Compute A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j] */
    movsd   %xmm2, %xmm4
    mulsd   (%r12,%rax,8), %xmm4   /* u1[i]*v1[j] */
    movsd   %xmm3, %xmm5
    mulsd   (%r10,%rax,8), %xmm5   /* u2[i]*v2[j] */
    addsd   %xmm5, %xmm4           /* u1[i]*v1[j] + u2[i]*v2[j] */
    
    movsd   (%rsi,%rax,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rsi,%rax,8)
    
    incq    %rax
    jmp     .Lloop1_j
.Lend1_j:
    
    incq    %r11
    jmp     .Lloop1_i
.Lend1_i:

    /* Step 2: x[i] += beta * sum_j A[j][i] * y[j] */
    movsd   -16(%rsp), %xmm1  /* beta */
    
    xorq    %r11, %r11        /* i = 0 */
.Lloop2_i:
    cmpq    %r15, %r11
    jge     .Lend2_i
    
    xorpd   %xmm6, %xmm6      /* sum = 0 */
    xorq    %rax, %rax        /* j = 0 */
.Lloop2_j:
    cmpq    %r15, %rax
    jge     .Lend2_j
    
    /* A[j*n + i] */
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %r11, %rdi
    movsd   (%r14,%rdi,8), %xmm7
    mulsd   (%rcx,%rax,8), %xmm7    /* y[j] */
    addsd   %xmm7, %xmm6
    
    incq    %rax
    jmp     .Lloop2_j
.Lend2_j:
    
    /* sum * beta */
    mulsd   %xmm1, %xmm6
    /* add to x[i] */
    movsd   (%r8,%r11,8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r8,%r11,8)
    
    incq    %r11
    jmp     .Lloop2_i
.Lend2_i:

    /* Step 3: x[i] += z[i] */
    xorq    %r11, %r11
.Lloop3:
    cmpq    %r15, %r11
    jge     .Lend3
    movsd   (%r8,%r11,8), %xmm7
    addsd   (%rdx,%r11,8), %xmm7
    movsd   %xmm7, (%r8,%r11,8)
    incq    %r11
    jmp     .Lloop3
.Lend3:

    /* Step 4: w[i] += alpha * sum_j A[i][j] * x[j] */
    movsd   -8(%rsp), %xmm0   /* alpha */
    
    xorq    %r11, %r11        /* i = 0 */
.Lloop4_i:
    cmpq    %r15, %r11
    jge     .Lend4_i
    
    xorpd   %xmm6, %xmm6      /* sum = 0 */
    
    /* Compute base address for row i */
    movq    %r11, %rax
    imulq   %r15, %rax
    shlq    $3, %rax          /* multiply by 8 for double */
    leaq    (%r14,%rax), %rsi  /* row_base = A + i*n*8 */
    
    xorq    %rax, %rax        /* j = 0 */
.Lloop4_j:
    cmpq    %r15, %rax
    jge     .Lend4_j
    
    /* A[i*n + j] * x[j] */
    movsd   (%rsi,%rax,8), %xmm7
    mulsd   (%r8,%rax,8), %xmm7   /* x[j] */
    addsd   %xmm7, %xmm6
    
    incq    %rax
    jmp     .Lloop4_j
.Lend4_j:
    
    /* sum * alpha */
    mulsd   %xmm0, %xmm6
    /* add to w[i] */
    movsd   (%r9,%r11,8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9,%r11,8)
    
    incq    %r11
    jmp     .Lloop4_i
.Lend4_i:

    /* epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
