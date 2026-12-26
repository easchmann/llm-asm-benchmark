.globl syrk
.text

/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A */

syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    /* Save parameters to non-volatile registers */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* m */
    movq %rdx, %r14          /* C */
    movq %rcx, %r15          /* A */
    
    /* Save alpha and beta on stack */
    vmovsd %xmm0, -8(%rbp)   /* alpha */
    vmovsd %xmm1, -16(%rbp)  /* beta */
    
    /* Loop over i = 0..n-1 */
    xorq %rbx, %rbx          /* i = 0 */
.Li_loop:
    cmpq %r12, %rbx
    jge .Ldone
    
    /* Loop over j = 0..i */
    xorq %r8, %r8            /* j = 0 */
.Lj_loop:
    cmpq %rbx, %r8
    jg .Lnext_i
    
    /* Compute dot product: sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k] */
    xorpd %xmm2, %xmm2       /* sum = 0.0 */
    xorq %r9, %r9            /* k = 0 */
    
    /* Vectorized loop for chunks of 4 */
    movq %r13, %r10
    shrq $2, %r10            /* number of 4-element chunks */
    testq %r10, %r10
    je .Lscalar
    
    vxorpd %ymm3, %ymm3, %ymm3   /* vector sum = 0.0 */
    
.Lvector_loop:
    cmpq %r10, %r9
    jge .Lvector_done
    
    /* Load A[i*m+k] */
    movq %r15, %rax
    imulq %r13, %rbx
    addq %r9, %rax
    shlq $3, %rbx
    addq %rbx, %rax
    shrq $3, %rbx
    vmovupd (%rax), %ymm4
    
    /* Load A[j*m+k] */
    movq %r15, %rax
    imulq %r13, %r8
    addq %r9, %rax
    shlq $3, %r8
    addq %r8, %rax
    shrq $3, %r8
    vmovupd (%rax), %ymm5
    
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    
    addq $4, %r9
    jmp .Lvector_loop

.Lvector_done:
    /* Reduce ymm3 to scalar in xmm2 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd %xmm3, %xmm2, %xmm2
    
.Lscalar:
    /* Scalar remainder loop */
.Lscalar_loop:
    cmpq %r13, %r9
    jge .Lcompute
    
    movq %r15, %rax
    imulq %r13, %rbx
    addq %r9, %rax
    shlq $3, %rbx
    addq %rbx, %rax
    shrq $3, %rbx
    movsd (%rax), %xmm4
    
    movq %r15, %rax
    imulq %r13, %r8
    addq %r9, %rax
    shlq $3, %r8
    addq %r8, %rax
    shrq $3, %r8
    movsd (%rax), %xmm5
    
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    
    incq %r9
    jmp .Lscalar_loop

.Lcompute:
    /* Compute C[i][j] = beta * C[i][j] + alpha * sum */
    movq %r14, %rax
    imulq %r12, %rbx
    addq %r8, %rax
    shlq $3, %rbx
    addq %rbx, %rax
    shrq $3, %rbx
    movsd (%rax), %xmm4       /* C[i][j] */
    
    vmovsd -16(%rbp), %xmm5   /* beta */
    vmulsd %xmm4, %xmm5, %xmm4
    
    vmovsd -8(%rbp), %xmm5    /* alpha */
    vmulsd %xmm2, %xmm5, %xmm5
    
    vaddsd %xmm4, %xmm5, %xmm4
    
    /* Store result */
    movq %r14, %rax
    imulq %r12, %rbx
    addq %r8, %rax
    shlq $3, %rbx
    addq %rbx, %rax
    shrq $3, %rbx
    movsd %xmm4, (%rax)
    
    incq %r8
    jmp .Lj_loop

.Lnext_i:
    incq %rbx
    jmp .Li_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
