/* axpy: y = a*x + y, for n doubles */
/* System V AMD64 ABI: */
/*   %rdi = n (long) */
/*   %rsi = a (double, passed in xmm0 per ABI for float args? Actually, doubles go in XMM registers) */
/* Wait: the function signature is void axpy(long n, double a, const double *x, double *y) */
/* In System V AMD64: */
/*   int/long args: first 6 in RDI, RSI, RDX, RCX, R8, R9 */
/*   floating point args: first 8 in XMM0-XMM7 */
/* But `a` is a double, so it goes in XMM0. */
/* However, the parameter order: n (long), a (double), x (ptr), y (ptr) */
/* So: RDI = n, XMM0 = a, RSI = x, RDX = y */
/* Wait, let me re-check: the ABI says integer/pointer args use RDI, RSI, RDX, RCX, R8, R9. Floating point use XMM0-XMM7. They are allocated separately. */
/* So for axpy(long n, double a, const double *x, double *y): */
/*   RDI = n */
/*   XMM0 = a */
/*   RSI = x */
/*   RDX = y */

.text
.globl axpy
.type axpy, @function

axpy:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* RDI = n, XMM0 = a, RSI = x, RDX = y */
    movq %rdi, %rbx      /* rbx = n */
    movq %rsi, %r12      /* r12 = x pointer */
    movq %rdx, %r13      /* r13 = y pointer */
    
    /* If n == 0, return early (though spec says n >= 1) */
    testq %rbx, %rbx
    jle .Lend
    
    /* We'll process in chunks. Use 4 doubles at a time (256-bit AVX) or 2 (128-bit SSE).
       Let's use 4 doubles per iteration with AVX (ymm registers). */
    
    /* Save a in a callee-saved xmm? XMM0 is caller-saved. Let's move it to a safe place.
       Actually, all XMM registers are caller-saved except... none are callee-saved in System V for x86-64.
       Wait, that's not right. Let me check: In System V AMD64 ABI, the XMM registers XMM0-XMM15 are all caller-saved (except XMM14? No, actually none are callee-saved).
       Hmm, actually I need to be careful. Let me just save a on the stack or in a callee-saved integer register? No, it's a double.
       
       Actually, looking it up: in the x86-64 System V ABI, none of the XMM registers are callee-saved. So I need to save them if I use them and need the values later.
       
       Let me save the value of a in a local stack slot, or just reload it each time. Since we'll be looping, let's save it on the stack. */
    
    /* Let's use a different approach: store a in a local variable on the stack */
    subq $16, %rsp
    movsd %xmm0, (%rsp)  /* save a on stack */
    
    /* Set up pointers */
    movq %r12, %r14      /* r14 = current x ptr */
    movq %r13, %r15      /* r15 = current y ptr */
    
    /* Load a into xmm0 once, we'll keep it there */
    movsd (%rsp), %xmm0  /* xmm0 = a */
    
    /* Main loop: process 4 doubles at a time */
.Lloop:
    /* Check if we have at least 4 elements left */
    cmpq $4, %rbx
    jl .Ltail
    
    /* Load 4 doubles from x (256 bits) */
    vmovupd (%r14), %ymm0
    /* Load 4 doubles from y (256 bits) */
    vmovupd (%r15), %ymm1
    /* ymm0 = a * ymm0; we need to multiply ymm0 by a (in xmm0) */
    /* Broadcast a to ymm2 */
    vmovsd %xmm0, %xmm1  /* hmm, let me think differently */
    
    /* Actually, let's do this more carefully: */
    /* We want: y[i] = a * x[i] + y[i] for i = 0..3 */
    
    /* Load 4 x values into ymm0 */
    vmovupd (%r14), %ymm0
    /* Load 4 y values into ymm1 */
    vmovupd (%r15), %ymm1
    /* Multiply ymm0 by a (broadcast a from xmm0 to ymm2) */
    vmovddup %xmm0, %ymm2   /* ymm2 = [a, a, a, a] */
    vmulpd %ymm2, %ymm0     /* ymm0 = a * x[0..3] */
    vaddpd %ymm0, %ymm1     /* ymm1 = a*x + y */
    vmovupd %ymm1, (%r15)   /* store back to y */
    
    addq $32, %r14
    addq $32, %r15
    subq $4, %rbx
    
    jmp .Lloop

.Ltail:
    /* Handle remaining 1-3 elements */
    testq %rbx, %rbx
    je .Lend
    
    /* Handle one by one */
.Ltail_loop:
    /* Load x[i] */
    movsd (%r14), %xmm1
    /* Multiply by a (xmm0) */
    mulsd %xmm0, %xmm1
    /* Load y[i] */
    movsd (%r15), %xmm2
    /* Add */
    addsd %xmm1, %xmm2
    /* Store back to y[i] */
    movsd %xmm2, (%r15)
    
    addq $8, %r14
    addq $8, %r15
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
    popq %rbp
    ret

.size axpy, .-axpy
