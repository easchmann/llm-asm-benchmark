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

    /* Save parameters */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* m */
    movq %rdx, %r14          /* C */
    movq %rcx, %r15          /* A */
    vmovsd %xmm0, -8(%rbp)   /* save alpha */
    vmovsd %xmm1, -16(%rbp)  /* save beta */

    /* loop over i = 0..n-1 */
    xorq %rbx, %rbx          /* i = 0 */
.Li_loop:
    cmpq %r12, %rbx
    jge .Ldone

    /* loop over j = 0..i */
    xorq %r8, %r8            /* j = 0 */
.Lj_loop:
    cmpq %rbx, %r8
    jg .Lnext_i

    /* compute dot product: sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k] */
    xorq %r9, %r9            /* k = 0 */
    xorpd %xmm2, %xmm2       /* sum = 0.0 */
    
    /* vectorized loop if m >= 4 */
    movq %r13, %r10
    shrq $2, %r10            /* number of 4-element chunks */
    testq %r10, %r10
    je .Lscalar
    
    vxorpd %ymm3, %ymm3, %ymm3   /* vector sum = 0.0 */
    
.Lvector_loop:
    cmpq %r10, %r9
    jge .Lvector_done
    
    /* load A[i*m+k], A[j*m+k] */
    movq %r15, %rax
    imulq %r13, %rbx
    addq %r9, %rax
    leaq (%rax,%rbx,8), %rax
    vmovupd (%rax), %ymm4
    
    movq %r15, %rax
    imulq %r13, %r8
    addq %r9, %rax
    leaq (%rax,%r8,8), %rax
    vmovupd (%rax), %ymm5
    
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    
    addq $4, %r9
    jmp .Lvector_loop

.Lvector_done:
    /* reduce ymm3 to scalar */
    vhaddpd %ymm3, %ymm3, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovapd %ymm3, %xmm3
    vmovapd %xmm3, %xmm2
    
.Lscalar:
    /* scalar remainder loop */
.Lscalar_loop:
    cmpq %r13, %r9
    jge .Lcompute
    
    movq %r15, %rax
    imulq %r13, %rbx
    addq %r9, %rax
    movsd (%rax,%rbx,8), %xmm4
    
    movq %r15, %rax
    imulq %r13, %r8
    addq %r9, %rax
    movsd (%rax,%r8,8), %xmm5
    
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    
    incq %r9
    jmp .Lscalar_loop

.Lcompute:
    /* compute result = beta * C[i*n+j] + alpha * sum */
    movq %r14, %rax
    imulq %r12, %rbx
    addq %r8, %rax
    leaq (%rax,%rbx,8), %rax
    movsd (%rax), %xmm4       /* C[i*n+j] */
    
    vmovsd -16(%rbp), %xmm5  /* beta */
    vmulsd %xmm4, %xmm5, %xmm4
    
    vmovsd -8(%rbp), %xmm5   /* alpha */
    vmulsd %xmm2, %xmm5, %xmm5
    
    vaddsd %xmm4, %xmm5, %xmm4
    
    /* store result */
    movq %r14, %rax
    imulq %r12, %rbx
    addq %r8, %rax
    leaq (%rax,%rbx,8), %rax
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
