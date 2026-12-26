/* axpy: y[i] = a * x[i] + y[i] for i = 0..n-1 */
    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* Save callee-saved registers if we use them; we don't, so skip */
    
    /* Set up registers for loop */
    movq    %rdi, %rcx          /* rcx = n_full = n / 4 */
    shrq    $2, %rcx            
    movq    %rdi, %rax          /* rax = n & 3 (remainder) */
    andq    $3, %rax
    
    /* Broadcast a into all 4 lanes of ymm1 */
    vbroadcastsd %xmm0, %ymm1
    
    /* Initialize pointers */
    movq    %rsi, %r8           /* r8 = x pointer */
    movq    %rdx, %r9           /* r9 = y pointer */
    
    /* Check if we have any full vector iterations */
    testq   %rcx, %rcx
    jz      .scalar_tail        /* skip vector loop if n < 4 */
    
    /* Vector loop: process 4 doubles at a time */
    .align 16
.Lvector_loop:
    vmovupd (%r8), %ymm2        /* load 4 x values */
    vmovupd (%r9), %ymm3        /* load 4 y values */
    vfmadd231pd %ymm2, %ymm1, %ymm3  /* ymm3 = a*x + y */
    vmovupd %ymm3, (%r9)        /* store result back */
    
    addq    $32, %r8            /* advance x pointer */
    addq    $32, %r9            /* advance y pointer */
    decq    %rcx
    jnz     .Lvector_loop
    
    /* Scalar tail loop for remaining 0-3 elements */
.scalar_tail:
    testq   %rax, %rax          /* if remainder == 0, done */
    jz      .Ldone
    
    movq    %rax, %rcx          /* loop counter = remainder */
    
    .align 16
.Lscalar_loop:
    vmovsd  (%r8), %xmm2        /* load single x value */
    vmovsd  (%r9), %xmm3        /* load single y value */
    vfmadd231sd %xmm2, %xmm0, %xmm3  /* xmm3 = a*x + y */
    vmovsd  %xmm3, (%r9)        /* store result */
    
    addq    $8, %r8             /* advance x pointer */
    addq    $8, %r9             /* advance y pointer */
    decq    %rcx
    jnz     .Lscalar_loop
    
.Ldone:
    vzeroupper                   /* clear upper AVX state before returning */
    ret
    .size axpy, .-axpy
