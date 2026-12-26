/* axpy: y = a*x + y, for n doubles */
/* System V AMD64 ABI: */
/*   RDI = n (long) */
/*   XMM0 = a (double) */
/*   RSI = x (const double *) */
/*   RDX = y (double *) */

.text
.globl axpy
.type axpy, @function

axpy:
    /* Save callee-saved registers we use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* RDI = n, XMM0 = a, RSI = x, RDX = y */
    movq %rdi, %rbx      /* rbx = n */
    movq %rsi, %r12      /* r12 = x pointer */
    movq %rdx, %r13      /* r13 = y pointer */
    
    /* If n <= 0, return early */
    testq %rbx, %rbx
    jle .Lend
    
    /* Save a on stack (since no callee-saved xmm) */
    subq $16, %rsp
    movsd %xmm0, (%rsp)
    
    /* Main loop: process 4 doubles at a time with AVX */
    /* Use ymm registers: 4 doubles per 256-bit register */
    
.Lloop:
    /* Check if we have at least 4 elements left */
    cmpq $4, %rbx
    jl .Ltail
    
    /* Load 4 doubles from x into ymm0 */
    vmovupd (%r12), %ymm0
    
    /* Load 4 doubles from y into ymm1 */
    vmovupd (%r13), %ymm1
    
    /* Load a into ymm2 (broadcast scalar to 4 lanes) */
    vmovsd (%rsp), %xmm2
    vmovddup %xmm2, %ymm2   /* ymm2 = [a, a, a, a] */
    
    /* ymm0 = a * x[0..3] */
    vmulpd %ymm0, %ymm2, %ymm2   /* ymm2 = ymm0 * ymm2 = x * a */
    
    /* ymm1 = a*x + y */
    vaddpd %ymm2, %ymm1, %ymm1   /* ymm1 = ymm2 + ymm1 */
    
    /* Store back to y */
    vmovupd %ymm1, (%r13)
    
    /* Advance pointers */
    addq $32, %r12      /* 4 doubles * 8 bytes = 32 bytes */
    addq $32, %r13
    subq $4, %rbx
    
    jmp .Lloop

.Ltail:
    /* Handle remaining 1-3 elements one by one */
    testq %rbx, %rbx
    je .Lend
    
.Ltail_loop:
    /* Load x[i] into xmm1 */
    movsd (%r12), %xmm1
    
    /* Load a into xmm2 (from stack) */
    movsd (%rsp), %xmm2
    
    /* xmm1 = a * x[i] */
    mulsd %xmm1, %xmm2   /* xmm2 = xmm1 * xmm2 = x[i] * a */
    
    /* Load y[i] into xmm3 */
    movsd (%r13), %xmm3
    
    /* xmm3 = a*x[i] + y[i] */
    addsd %xmm2, %xmm3
    
    /* Store back to y[i] */
    movsd %xmm3, (%r13)
    
    addq $8, %r12
    addq $8, %r13
    decq %rbx
    jne .Ltail_loop

.Lend:
    /* Restore stack */
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size axpy, .-axpy
