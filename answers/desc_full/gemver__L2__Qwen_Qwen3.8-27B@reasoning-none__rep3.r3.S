/*
 * gemver - x86-64 implementation
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V calling convention:
 *   %rdi = n
 *   %xmm0 = alpha (SSE scalar double)
 *   %xmm1 = beta  (SSE scalar double)
 *   %rdx = beta (not used in register, in xmm1)
 *   %rcx = A
 *   %r8  = u1
 *   %r9  = v1
 *   %r10 = u2
 *   %r11 = v2
 *   stack: w, x, y, z
 *
 * Wait, let me check the System V AMD64 ABI more carefully.
 * Integer args: rdi, rsi, rdx, rcx, r8, r9, r10, r11
 * Float args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
 *
 * For this function signature:
 *   long n            -> rdi
 *   double alpha      -> xmm0
 *   double beta       -> xmm1
 *   double *A         -> rdx (next integer arg after rdi)
 *   const double *u1  -> rcx
 *   const double *v1  -> r8
 *   const double *u2  -> r9
 *   const double *v2  -> r10
 *   double *w         -> r11
 *   double *x         -> stack
 *   const double *y   -> stack
 *   const double *z   -> stack
 *
 * Actually, the ABI intermixes integer and floating-point arguments in order.
 * Let me re-derive:
 *
 * Arguments in order:
 * 1. long n          -> rdi   (integer)
 * 2. double alpha    -> xmm0  (SSE)
 * 3. double beta     -> xmm1  (SSE)
 * 4. double *A       -> rsi   (integer, next free integer reg)
 * 5. const double *u1-> rdx   (integer)
 * 6. const double *v1-> rcx   (integer)
 * 7. const double *u2-> r8    (integer)
 * 8. const double *v2-> r9    (integer)
 * 9. double *w       -> r10   (integer)
 * 10. double *x      -> stack (8 bytes)
 * 11. const double *y-> stack (8 bytes)
 * 12. const double *z-> stack (8 bytes)
 *
 * Let me verify: The AMD64 ABI says integer args go in rdi, rsi, rdx, rcx, r8, r9, r10, r11
 * and SSE args go in xmm0-xmm7. They are assigned independently in order.
 *
 * Integer args in order: n, A, u1, v1, u2, v2, w, x, y, z
 * That's 10 integer args: rdi, rsi, rdx, rcx, r8, r9, r10, r11, then stack for last 2
 *
 * So:
 *   rdi  = n
 *   rsi  = A
 *   rdx  = u1
 *   rcx  = v1
 *   r8   = u2
 *   r9   = v2
 *   r10  = w
 *   r11  = x
 *   stack+8  = y
 *   stack+16 = z
 *
 * And:
 *   xmm0 = alpha
 *   xmm1 = beta
 */

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    /* Save callee-saved registers: rbx, rbp, r12-r15 */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp          /* 32 bytes local: alpha(8), beta(8), z_ptr(8), pad(8) */
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save alpha and beta to stack */
    movsd   %xmm0, -8(%rbp)     /* alpha at rbp-8 */
    movsd   %xmm1, -16(%rbp)    /* beta at rbp-16 */
    
    /* Save z pointer */
    movq    16(%rbp), -24(%rbp) /* z pointer from stack arg, store locally */
    
    /* Now set up pointers:
       r12 = n
       r13 = A
       r14 = u1
       r15 = v1
       rbx = u2
       rdi = v2 (but rdi is caller-saved, we can reuse)
       Let me reassign more carefully.
       
       From ABI:
       rdi = n
       rsi = A
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       r10 = w
       r11 = x
       
       I need to save all these. Let me use:
       r12 = n
       r13 = A
       r14 = u1
       r15 = v1
       rbx = u2
       r10 = v2  (r10 was w, but I'll save w separately)
       
       Wait, I need w and x too. Let me use more stack space.
    */
    
    /* Let me redo the frame with more space */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    /* Start over with cleaner setup */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp           /* 64 bytes of local space */
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save alpha and beta */
    movsd   %xmm0, -8(%rbp)     /* alpha */
    movsd   %xmm1, -16(%rbp)    /* beta */
    
    /* Save z pointer: it's at original rsp+16. After push rbp, rsp moved down.
       At entry, stack layout (from original rsp):
       original_rsp + 0: return address
       original_rsp + 8: y
       original_rsp + 16: z
       
       After pushq %rbp, rbp = original_rsp.
       So z is at rbp + 16.
    */
    movq    16(%rbp), -24(%rbp)  /* z pointer */
    
    /* Now map all parameters:
       rdi = n     -> r12
       rsi = A     -> r13
       rdx = u1    -> r14
       rcx = v1    -> r15
       r8  = u2    -> rbx
       r9  = v2    -> r10 (r10 was w, save w to stack)
       r10 = w     -> stack -32(%rbp)
       r11 = x     -> stack -40(%rbp)
    */
    
    movq    %rdi, %r12           /* n */
    movq    %rsi, %r13           /* A */
    movq    %rdx, %r14           /* u1 */
    movq    %rcx, %r15           /* v1 */
    movq    %r8, %rbx            /* u2 */
    movq    %r9, %r10            /* v2 */
    movq    %r10, -32(%rbp)      /* w */
    movq    %r11, -40(%rbp)      /* x */
    /* y is at 8(%rbp), z is at -24(%rbp) (saved above) */
    
    /* 
     * Step 1: A = A + u1 * v1^T + u2 * v2^T
     * For i = 0 to n-1:
     *   For j = 0 to n-1:
     *     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
     */
    
    xorl    %edi, %edi            /* i = 0 */
.Lstep1_outer:
    cmpq    %r12, %rdi
    jge     .Lstep1_done

    /* Load u1[i] and u2[i] */
    movsd   (%r14, %rdi, 8), %xmm4    /* u1[i] */
    movsd   (%rbx, %rdi, 8), %xmm5    /* u2[i] */

    /* Compute row base address for A: r13 + i*n*8 */
    movq    %r12, %rsi
    mulq    %rdi                    /* rsi = i * n */
    
    xorl    %edx, %edx            /* j = 0 */
.Lstep1_inner:
    cmpq    %r12, %rdx
    jge     .Lstep1_next_row

    /* Load v1[j] and v2[j] */
    movsd   (%r15, %rdx, 8), %xmm0    /* v1[j] */
    movsd   (%r10, %rdx, 8), %xmm1    /* v2[j] */

    /* Compute u1[i]*v1[j] + u2[i]*v2[j] */
    movsd   %xmm4, %xmm2
    mulsd   %xmm0, %xmm2          /* xmm2 = u1[i]*v1[j] */
    movsd   %xmm5, %xmm3
    mulsd   %xmm1, %xmm3          /* xmm3 = u2[i]*v2[j] */
    addsd   %xmm3, %xmm2          /* xmm2 = sum */

    /* A[i*n + j] += xmm2; index = i*n + j */
    movq    %rsi, %rax
    addq    %rdx, %rax            /* rax = i*n + j */
    addsd   %xmm2, (%r13, %rax, 8)

    incq    %rdx
    jmp     .Lstep1_inner
.Lstep1_next_row:
    incq    %rdi
    jmp     .Lstep1_outer
.Lstep1_done:

    /*
     * Step 2: x = x + beta * A^T * y + z
     * For i = 0 to n-1:
     *   t = sum_{j=0}^{n-1} A[j*n + i] * y[j]
     *   x[i] += beta * t + z[i]
     */
    
    movq    -40(%rbp), %r11       /* x */
    movq    8(%rbp), %r14         /* y - but r14 was u1! Let me use a different reg */
    
    /* Let me reload y properly. y is at 8(%rbp) */
    movq    8(%rbp), %r15         /* y - r15 was v1, no longer needed */
    
    xorl    %edi, %edi            /* i = 0 */
.Lstep2_outer:
    cmpq    %r12, %rdi
    jge     .Lstep2_done

    xorps   %xmm0, %xmm0          /* t = 0 */

    xorl    %edx, %edx            /* j = 0 */
.Lstep2_inner:
    cmpq    %r12, %rdx
    jge     .Lstep2_next_i

    /* A[j*n + i]: index = j*n + i */
    movq    %r12, %rax
    mulq    %rdx                    /* rax = j*n */
    addq    %rdi, %rax             /* rax = j*n + i */
    movsd   (%r13, %rax, 8), %xmm1    /* A[j*n+i] */

    movsd   (%r15, %rdx, 8), %xmm2    /* y[j] */

    mulsd   %xmm2, %xmm1              /* A[j*n+i] * y[j] */
    addsd   %xmm1, %xmm0              /* t += ... */

    incq    %rdx
    jmp     .Lstep2_inner
.Lstep2_next_i:

    /* x[i] += beta * t + z[i] */
    movsd   -16(%rbp), %xmm1        /* beta */
    mulsd   %xmm0, %xmm1            /* beta * t */
    
    movq    -24(%rbp), %rax         /* z pointer */
    movsd   (%rax, %rdi, 8), %xmm2 /* z[i] */
    
    addsd   %xmm2, %xmm1            /* beta*t + z[i] */
    addsd   %xmm1, (%r11, %rdi, 8)  /* x[i] += ... */

    incq    %rdi
    jmp     .Lstep2_outer
.Lstep2_done:

    /*
     * Step 3: w = w + alpha * A * x
     * For i = 0 to n-1:
     *   t = sum_{j=0}^{n-1} A[i*n + j] * x[j]
     *   w[i] += alpha * t
     */
    
    movq    -32(%rbp), %r11         /* w */
    movq    -40(%rbp), %r14         /* x - r14 was u1, no longer needed */
    
    xorl    %edi, %edi            /* i = 0 */
.Lstep3_outer:
    cmpq    %r12, %rdi
    jge     .Lstep3_done

    /* Compute i*n for row offset */
    movq    %r12, %rsi
    mulq    %rdi                    /* rsi = i*n */

    xorps   %xmm0, %xmm0          /* t = 0 */

    xorl    %edx, %edx            /* j = 0 */
.Lstep3_inner:
    cmpq    %r12, %rdx
    jge     .Lstep3_next_i

    /* A[i*n + j]: index = rsi + rdx */
    movq    %rsi, %rax
    addq    %rdx, %rax            /* rax = i*n + j */
    movsd   (%r13, %rax, 8), %xmm1    /* A[i*n+j] */
    
    movsd   (%r14, %rdx, 8), %xmm2   /* x[j] */
    
    mulsd   %xmm2, %xmm1              /* A[i*n+j] * x[j] */
    addsd   %xmm1, %xmm0              /* t += ... */
    
    incq    %rdx
    jmp     .Lstep3_inner
.Lstep3_next_i:
    
    /* w[i] += alpha * t */
    movsd   -8(%rbp), %xmm1          /* alpha */
    mulsd   %xmm0, %xmm1             /* alpha * t */
    addsd   %xmm1, (%r11, %rdi, 8)   /* w[i] += ... */

    incq    %rdi
    jmp     .Lstep3_outer
.Lstep3_done:

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
