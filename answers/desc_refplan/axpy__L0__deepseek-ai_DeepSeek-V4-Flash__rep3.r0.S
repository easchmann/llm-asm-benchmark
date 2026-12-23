/* axpy: y[i] = a * x[i] + y[i] for i = 0..n-1 */
    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* rdi = n, rsi = x, rdx = y, xmm0 = a */
    
    /* Broadcast a to all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0
    
    /* Compute n rounded down to multiple of 4 */
    movq %rdi, %rax
    andq $-4, %rax          /* rax = n & ~3, end of vector loop */
    
    /* Vector loop: process 4 elements at a time */
    xorl %ecx, %ecx         /* i = 0 */
    cmpq %rax, %rcx         /* if i >= rax, skip vector loop */
    jge .Lscalar_loop
    
.Lvector_loop:
    /* Load x[i..i+3] and y[i..i+3] */
    vmovupd (%rsi,%rcx,8), %ymm1   /* x[i] */
    vfmadd231pd %ymm1, %ymm0, %ymm2 /* We actually need y[i] + a*x[i] */
    /* But we need the original y loaded first */
    vmovupd (%rdx,%rcx,8), %ymm2   /* y[i] */
    vmulpd %ymm1, %ymm0, %ymm1     /* a * x[i] */
    vaddpd %ymm2, %ymm1, %ymm1     /* result */
    vmovupd %ymm1, (%rdx,%rcx,8)   /* store back */
    
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop
    
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone
    
.Lscalar_body:
    /* y[i] = a * x[i] + y[i] */
    vmovsd (%rsi,%rcx,8), %xmm1    /* x[i] */
    vmulpd %ymm0, %ymm1, %ymm1     /* a * x[i] (low lane) */
    vmovsd (%rdx,%rcx,8), %xmm2    /* y[i] */
    vaddsd %xmm2, %xmm1, %xmm1     /* y[i] + a*x[i] */
    vmovsd %xmm1, (%rdx,%rcx,8)    /* store */
    
    incq %rcx
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
