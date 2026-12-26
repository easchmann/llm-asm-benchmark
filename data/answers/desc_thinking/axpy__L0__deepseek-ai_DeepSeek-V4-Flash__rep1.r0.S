/* axpy: y[i] = a * x[i] + y[i] */
.text
.globl axpy
axpy:
    /* System V: RDI=n, XMM0=a, RSI=x, RDX=y */
    /* Use AVX2 for 4 double vectorization */
    
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Copy parameters */
    movq %rdi, %r8          /* n */
    movq %rsi, %r9          /* x */
    movq %rdx, %r10         /* y */
    
    /* Broadcast scalar a to all lanes */
    vbroadcastsd %xmm0, %ymm0
    
    /* Vectorized loop: process 4 doubles per iteration */
    movq %r8, %rax
    shrq $2, %rax           /* number of 4-element blocks */
    testq %rax, %rax
    je .Lscalar_loop        /* if fewer than 4 elements, go scalar */
    
    /* Main vector loop */
.Lvector_loop:
    vmovupd (%r9), %ymm1    /* load x[0..3] */
    vmulpd %ymm0, %ymm1, %ymm1 /* a * x */
    vmovupd (%r10), %ymm2   /* load y[0..3] */
    vaddpd %ymm2, %ymm1, %ymm1 /* a*x + y */
    vmovupd %ymm1, (%r10)   /* store result */
    
    addq $32, %r9           /* x += 4 (8 bytes each) */
    addq $32, %r10          /* y += 4 */
    decq %rax
    jne .Lvector_loop
    
    /* Remaining elements: n % 4 */
    movq %r8, %rax
    andq $3, %rax
    je .Ldone               /* if exactly multiple of 4, done */
    
    /* Scalar loop for remaining */
.Lscalar_loop:
    movsd (%r9), %xmm1      /* load x[i] */
    mulsd %xmm0, %xmm1      /* a * x */
    movsd (%r10), %xmm2     /* load y[i] */
    addsd %xmm2, %xmm1      /* a*x + y */
    movsd %xmm1, (%r10)     /* store result */
    
    addq $8, %r9
    addq $8, %r10
    decq %rax
    jne .Lscalar_loop
    
.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    
    vzeroupper              /* clear upper bits of ymm registers */
    ret
