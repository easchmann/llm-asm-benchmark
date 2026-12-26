    .text
    .globl gesummv

gesummv:
    /*
     * void gesummv(long n, double alpha, double beta, const double *A, 
     *              const double *B, double *tmp, const double *x, double *y)
     *
     * System V AMD64:
     *   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
     *   xmm0 = alpha, xmm1 = beta
     */

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    subq    $32, %rsp          /* 32 bytes for alpha, beta, and temporaries */

    /* Save alpha and beta */
    movsd   %xmm0, (%rsp)         /* [rsp+0] = alpha */
    movsd   %xmm1, 8(%rsp)        /* [rsp+8] = beta */

    /* Load arguments */
    movq    %rdi, %r12            /* r12 = n */
    movq    %rsi, %r13            /* r13 = A */
    movq    %rdx, %r14            /* r14 = B */
    movq    %rcx, %r15            /* r15 = tmp */
    movq    %r8, %rbx             /* rbx = x */
    /* y is in r9, but r9 is caller-saved and we need it. 
       Let's save y pointer. We'll use another callee-saved reg. */
    /* Actually, let me use rbp for y? No, rbp is the frame pointer. */
    /* Let me use a different approach - just use r9 carefully or save it. */
    
    /* Let me save y to a callee-saved register. We have r12-r15, rbx, rbp used.
       Let me reorganize:
       r12 = n
       r13 = A
       r14 = B  
       r15 = tmp
       rbx = x
       We need y. Let's save it to memory or use another reg.
       Actually, I can just reload from... no, I need the pointer.
       Let me push r9 as well. */
    
    /* I already used 5 callee-saved GPRs: rbp, r12, r13, r14, r15, rbx.
       That's 6. Let me check - I pushed rbp, r12, r13, r14, r15, rbx = 6 pushes.
       I need one more for y. Let me also push r11 or something. */
    
    /* Let me redo the prologue more carefully. */
    addq    $32, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp

    /* Clean start */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    subq    $16, %rsp

    movsd   %xmm0, (%rsp)         /* alpha */
    movsd   %xmm1, 8(%rsp)        /* beta */

    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* A */
    movq    %rdx, %r14            /* B */
    movq    %rcx, %r15            /* tmp */
    movq    %r8, %rbx             /* x */
    /* For y, I'll just use r9 directly and be careful, or... 
       Actually, let me just move r9 to a local spot.
       The issue is I need the y pointer throughout. Let me save it. */
    /* I have room - let me add another push for r9 equivalent. 
       Actually, I can just keep y in a callee-saved reg. 
       Let me use: the 5 callee-saved GPRs I have are r12, r13, r14, r15, rbx.
       I need one more for y. Let me use rbp (frame pointer) - no, that's bad.
       
       Solution: just store y pointer on stack. */
    movq    %r9, 16(%rsp)         /* save y pointer on stack */
    subq    $8, %rsp              /* extra 8 bytes, so now 24 bytes total */
    addq    $8, %rsp              /* undo, keep 16 bytes for alpha/beta, store y separately */
    
    /* This is getting complicated. Let me just allocate enough stack. */
    addq    $16, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp

    /* Final clean implementation */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    subq    $48, %rsp             /* 48 bytes: 16 for alpha/beta, rest for temps */

    movsd   %xmm0, (%rsp)         /* [rsp+0] = alpha */
    movsd   %xmm1, 8(%rsp)        /* [rsp+8] = beta */

    movq    %rdi, %r12            /* r12 = n */
    movq    %rsi, %r13            /* r13 = A */
    movq    %rdx, %r14            /* r14 = B */
    movq    %rcx, %r15            /* r15 = tmp */
    movq    %r8, %rbx             /* rbx = x */
    movq    %r9, 16(%rsp)         /* [rsp+16] = y */

    testq   %r12, %r12
    je      .Lexit

    xorq    %rdi, %rdi            /* i = 0 */

.Lrow_loop:
    cmpq    %r12, %rdi
    jge     .Lexit

    /* Compute row pointers: A_row = A + i*n*8, B_row = B + i*n*8 */
    movq    %r12, %rax
    imulq   %rdi, %rax
    leaq    (%r13, %rax, 8), %rax   /* rax = A_row */
    movq    %r12, %rcx              /* Wait, rcx is used... no, rcx was tmp. 
                                       I saved tmp in r15. rcx is free now? 
                                       No, rcx is caller-saved and I moved tmp to r15.
                                       So rcx is free. But I'm using it for y storage location. */
    /* Let me use different registers. */
    movq    %r12, %r10
    imulq   %rdi, %r10
    leaq    (%r14, %r10, 8), %r10   /* r10 = B_row */

    /* Zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 0 (A*x accumulator) */
    vxorpd  %ymm1, %ymm1, %ymm1     /* ymm1 = 0 (B*x accumulator) */

    /* Vector loop: process 4 columns at a time */
    movq    %r12, %rsi               /* rsi = n */
    andq    $-4, %rsi                /* rsi = n & ~3 */
    
    /* A_row is in rax, B_row is in r10, x is in rbx */
    xorq    %rdx, %rdx               /* rdx = j (column offset in doubles) */

    cmpq    $0, %rsi
    je      .Lscalar_loop

    .Lvec_loop:
    /* Load 4 doubles from A_row + rdx*8 */
    vmovupd (%rax, %rdx, 8), %ymm2
    /* Load 4 doubles from B_row + rdx*8 */
    vmovupd (%r10, %rdx, 8), %ymm3
    /* Load 4 doubles from x + rdx*8 */
    vmovupd (%rbx, %rdx, 8), %ymm4

    /* ymm0 += ymm2 * ymm4  (A*x) */
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    /* ymm1 += ymm3 * ymm4  (B*x) */
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $4, %rdx
    cmpq    %rsi, %rdx
    jl      .Lvec_loop

    /* Reduce vector accumulators to scalars */
    /* ymm0: sum of A*x for vector part */
    vextractf128 $1, %ymm0, %ymm2
    vaddpd    %xmm0, %xmm2, %xmm0
    /* xmm0 = [a+c, b+d] */
    vshufpd   $5, %xmm0, %xmm0, %xmm0
    haddpd    %xmm0, %xmm0
    /* xmm0 = total A*x sum for vector part */

    /* ymm1: sum of B*x for vector part */
    vextractf128 $1, %ymm1, %ymm2
    vaddpd    %xmm1, %xmm2, %xmm1
    vshufpd   $5, %xmm1, %xmm1, %xmm1
    haddpd    %xmm1, %xmm1
    /* xmm1 = total B*x sum for vector part */

    /* If there are scalar remainder columns, process them */
    movq    %rsi, %rdx               /* rdx = start of scalar part */
    cmpq    %r12, %rdx
    je      .Lfinish_row

    .Lscalar_loop:
    /* Load A[i][rdx], B[i][rdx], x[rdx] */
    movsd   (%rax, %rdx, 8), %xmm2
    movsd   (%r10, %rdx, 8), %xmm3
    movsd   (%rbx, %rdx, 8), %xmm4

    /* xmm0 += A[i][rdx] * x[rdx] */
    vmulpd  %xmm4, %xmm2, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0

    /* xmm1 += B[i][rdx] * x[rdx] */
    vmulpd  %xmm4, %xmm3, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1

    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lscalar_loop

.Lfinish_row:
    /* xmm0 = sum of A*x for this row */
    /* xmm1 = sum of B*x for this row */

    /* Store tmp[i] = xmm0 */
    movsd   %xmm0, (%r15, %rdi, 8)

    /* y[i] = alpha * xmm0 + beta * xmm1 */
    movsd   (%rsp), %xmm2            /* alpha */
    movsd   8(%rsp), %xmm3           /* beta */

    vfmadd231sd %xmm3, %xmm1, %xmm0  /* xmm0 = alpha*xmm0 + beta*xmm1 */
    /* Wait: vfmadd231sd %xmm3, %xmm1, %xmm0 computes xmm0 = xmm3*xmm1 + xmm0
       But xmm0 currently has alpha*sum_A, and we want alpha*sum_A + beta*sum_B.
       So: xmm0 = (alpha*sum_A) + beta*sum_B
       vfmadd231sd %xmm3, %xmm1, %xmm0 does: xmm0 = xmm3 * xmm1 + xmm0
       = beta * sum_B + (alpha * sum_A). Yes! That's correct. */

    /* Store y[i] */
    movq    16(%rsp), %rcx           /* load y pointer */
    movsd   %xmm0, (%rcx, %rdi, 8)

    addq    $1, %rdi
    jmp     .Lrow_loop

.Lexit:
    addq    $48, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    vzeroupper
    ret
