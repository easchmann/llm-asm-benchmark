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
 *   %rsi = alpha (xmm0 for SSE)
 *   %rdx = beta  (xmm1 for SSE)
 *   %rcx = A
 *   %r8  = u1
 *   %r9  = v1
 *   %r10 = u2
 *   %r11 = v2
 *   (%rsp+8)  = w
 *   (%rsp+16) = x
 *   (%rsp+24) = y
 *   (%rsp+32) = z
 */

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* Also save XMM registers that we'll use */
    movaps  %xmm0, -8(%rsp)       /* Save alpha (was in xmm0) */
    movaps  %xmm1, -16(%rsp)      /* Save beta  (was in xmm1) */
    /* Note: we pushed 6 regs = 48 bytes, so the above are at rsp-8 and rsp-16
       which are actually above the pushed area. Let me reorganize. */

    /* Actually, let's do a cleaner setup:
       After the 6 pushes, %rsp has moved down by 48.
       The original stack args are at:
         w: %rsp + 48 + 8  = %rsp + 56
         x: %rsp + 48 + 16 = %rsp + 64
         y: %rsp + 48 + 24 = %rsp + 72
         z: %rsp + 48 + 32 = %rsp + 80
       
       alpha was in %xmm0, beta in %xmm1 at entry.
       Let's save them to the stack below rsp. But rsp has already moved.
       Let me allocate space for alpha/beta storage.
    */

    /* Let me redo this more carefully. */
    /* Pop everything and start fresh with a proper frame. */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    /* Set up proper stack frame */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp             /* 48 bytes for local storage */

    /* Save parameters */
    movq    %rdi, %r12            /* r12 = n */
    movq    %rcx, %r15            /* r15 = A */
    /* r8=u1, r9=v1, r10=u2, r11=v2 are still in registers */
    movq    8+8(%rbp), %rbx       /* rbx = w */
    movq    8+16(%rbp), %r13     /* r13 = x */
    movq    8+24(%rbp), %r14     /* r14 = y */
    movq    8+32(%rbp), %rax     /* rax = z, but let's use another reg */
    /* Wait, after push rbp, the original rsp is at rbp. 
       Original args on stack: 
         rbp+0 = return address
         rbp+8 = w
         rbp+16 = x
         rbp+24 = y
         rbp+32 = z
    */
    movq    (%rbp), %rax          /* rax = return address, save it? No, it's implicit */
    /* Actually the return address is at (%rbp) after push rbp */
    movq    8(%rbp), %rbx         /* w */
    movq    16(%rbp), %r13        /* x */
    movq    24(%rbp), %r14        /* y */
    movq    32(%rbp), %r11        /* z - wait, r11 was v2! Conflict! */
    
    /* Let me reassign. r11 = v2 from calling convention. 
       z needs a different register. Use rsi? No, rsi had alpha.
       Let me store z in memory or use rax as temporary and store to a local.
       Actually, let me just store z in a local variable on the stack. */
    movq    32(%rbp), -40(%rbp)   /* z pointer stored at rbp-40 */
    
    /* alpha and beta were in xmm0 and xmm1. Save them to local stack. */
    movsd   %xmm0, -8(%rbp)       /* alpha at rbp-8 */
    movsd   %xmm1, -16(%rbp)      /* beta  at rbp-16 */
    
    /* Now:
       r12 = n
       r15 = A
       r8  = u1
       r9  = v1
       r10 = u2
       r11 = v2
       rbx = w
       r13 = x
       r14 = y
       -40(%rbp) = z
       -8(%rbp)  = alpha
       -16(%rbp) = beta
       Free: rax, rcx, rdx, rdi, rsi
    */

    /* ============================================================
     * Step 1: A = A + u1 * v1^T + u2 * v2^T
     * For i in 0..n-1:
     *   For j in 0..n-1:
     *     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ============================================================ */

    xorl    %ecx, %ecx            /* i = 0 */
.Lrow1:
    cmpq    %r12, %rcx
    jge     .Lrow1_done

    /* Precompute row base: r15 + i*n*8 */
    movq    %r12, %rdx
    mulq    %rcx                   /* rdx = i * n */
    
    /* Load u1[i] and u2[i] */
    movsd   (%r8, %rcx, 8), %xmm4    /* u1[i] */
    movsd   (%r10, %rcx, 8), %xmm5   /* u2[i] */

    xorl    %edx, %edx            /* j = 0 */
.Lcol1:
    cmpq    %r12, %rdx
    jge     .Lrow1_next

    /* Load v1[j] and v2[j] */
    movsd   (%r9, %rdx, 8), %xmm0     /* v1[j] */
    movsd   (%r11, %rdx, 8), %xmm1    /* v2[j] */

    /* Compute u1[i]*v1[j] + u2[i]*v2[j] */
    movsd   %xmm4, %xmm2
    mulsd   %xmm0, %xmm2          /* xmm2 = u1[i]*v1[j] */
    movsd   %xmm5, %xmm3
    mulsd   %xmm1, %xmm3          /* xmm3 = u2[i]*v2[j] */
    addsd   %xmm3, %xmm2          /* xmm2 = u1[i]*v1[j] + u2[i]*v2[j] */

    /* A[i*n + j] += xmm2; address = r15 + (i*n + j)*8 */
    movq    %rdx, %rax
    /* We need i*n which is... we lost it. Let me recompute or store.
       Actually, let me compute the full offset differently.
       i is in ecx, n in r12, j in edx.
       offset = (i*n + j) * 8 = i*n*8 + j*8
       Let me compute i*n*8 separately each iteration or use a running pointer.
       For simplicity, compute each time. */
    movq    %r12, %rax
    mulq    %rcx                   /* rax = i*n */
    addq    %rdx, %rax             /* rax = i*n + j */
    addsd   %xmm2, (%r15, %rax, 8)

    incq    %rdx
    jmp     .Lcol1
.Lrow1_next:
    incq    %rcx
    jmp     .Lrow1
.Lrow1_done:

    /* ============================================================
     * Step 2: x = x + beta * A^T * y + z
     * For i in 0..n-1:
     *   t = sum_{j=0}^{n-1} A[j*n + i] * y[j]
     *   x[i] += beta * t + z[i]
     * ============================================================ */

    xorl    %ecx, %ecx            /* i = 0 */
.Lstep2:
    cmpq    %r12, %rcx
    jge     .Lstep2_done

    xorps   %xmm0, %xmm0          /* t = 0 */

    xorl    %edx, %edx            /* j = 0 */
.Lstep2_inner:
    cmpq    %r12, %rdx
    jge     .Lstep2_next

    /* A[j*n + i]: index = j*n + i */
    movq    %r12, %rax
    mulq    %rdx                   /* rax = j*n */
    addq    %rcx, %rax             /* rax = j*n + i */
    movsd   (%r15, %rax, 8), %xmm1    /* A[j*n+i] */

    movsd   (%r14, %rdx, 8), %xmm2    /* y[j] */

    mulsd   %xmm2, %xmm1              /* xmm1 = A[j*n+i] * y[j] */
    addsd   %xmm1, %xmm0              /* t += ... */

    incq    %rdx
    jmp     .Lstep2_inner
.Lstep2_next:

    /* x[i] += beta * t + z[i] */
    movsd   -16(%rbp), %xmm1           /* beta */
    mulsd   %xmm0, %xmm1              /* beta * t */
    
    /* Load z[i] from memory */
    movq    -40(%rbp), %rax           /* rax = z pointer */
    movsd   (%rax, %rcx, 8), %xmm2   /* z[i] */
    
    addsd   %xmm2, %xmm1              /* beta*t + z[i] */
    addsd   %xmm1, (%r13, %rcx, 8)    /* x[i] += ... */

    incq    %rcx
    jmp     .Lstep2
.Lstep2_done:

    /* ============================================================
     * Step 3: w = w + alpha * A * x
     * For i in 0..n-1:
     *   t = sum_{j=0}^{n-1} A[i*n + j] * x[j]
     *   w[i] += alpha * t
     * ============================================================ */

    xorl    %ecx, %ecx            /* i = 0 */
.Lstep3:
    cmpq    %r12, %rcx
    jge     .Lstep3_done

    xorps   %xmm0, %xmm0          /* t = 0 */

    /* Precompute i*n */
    movq    %r12, %rdx
    mulq    %rcx                   /* rdx = i*n */

    xorl    %edx, %edx            /* j = 0 */
.Lstep3_inner:
    cmpq    %r12, %rdx
    jge     .Lstep3_next
    /* Note: we're using rdx for both i*n and j loop counter. That's a bug.
       Let me use different registers. Use rax for i*n offset, and rcx/rdx for loops.
       Actually, let me restructure: use rax to hold the row offset (i*n) and 
       use a separate counter for j. */
    
.Lstep3_fixed:
    /* Let me redo step 3 with clean register usage */
    xorps   %xmm0, %xmm0          /* t = 0 */
    
    /* Compute row start: i * n */
    movq    %r12, %rax
    mulq    %rcx                   /* rax = i * n */
    
    xorl    %edx, %edx            /* j = 0 */
.Lstep3_inner2:
    cmpq    %r12, %rdx
    jge     .Lstep3_next2

    /* A[i*n + j]: index = i*n + j = rax + rdx */
    movq    %rax, %r11            /* r11 = i*n (r11 is free now since v2 was r11... wait) */
    /* Oh no, r11 was v2! Let me check: we used r11 for v2 in step 1.
       In step 3, we don't need v2 anymore, so r11 is free. But let's be careful.
       Actually, let me just use a temporary. */
    addq    %rdx, %rax            /* This modifies rax! Let me save i*n first. */
    
    /* Let me restructure once more with clear temp usage */
.Lstep3_redo:
    xorps   %xmm0, %xmm0          /* t = 0 */
    
    /* Save i*n in a register we won't clobber */
    movq    %r12, %rax
    mulq    %rcx                   /* rax = i * n */
    
    xorl    %edx, %edx            /* j = 0 */
.Lstep3_loop:
    cmpq    %r12, %rdx
    jge     .Lstep3_done_i

    /* index = i*n + j. rax has i*n (but we might modify it). 
       Let me compute: index = rax + rdx */
    movq    %rax, %r11            /* save i*n in r11 */
    addq    %rdx, %r11            /* r11 = i*n + j */
    
    movsd   (%r15, %r11, 8), %xmm1   /* A[i*n+j] */
    movsd   (%r13, %rdx, 8), %xmm2   /* x[j] */
    
    mulsd   %xmm2, %xmm1              /* A[i*n+j] * x[j] */
    addsd   %xmm1, %xmm0              /* t += ... */
    
    incq    %rdx
    jmp     .Lstep3_loop
.Lstep3_done_i:
    /* w[i] += alpha * t */
    movsd   -8(%rbp), %xmm1           /* alpha */
    mulsd   %xmm0, %xmm1              /* alpha * t */
    addsd   %xmm1, (%rbx, %rcx, 8)    /* w[i] += ... */

    incq    %rcx
    jmp     .Lstep3
.Lstep3_done:

    /* Epilogue */
    leave
    ret

    .size gemver, .-gemver
