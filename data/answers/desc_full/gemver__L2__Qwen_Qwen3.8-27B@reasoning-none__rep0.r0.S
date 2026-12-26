/*
 * gemver implementation in x86-64 assembly (AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Computes in order:
 *   1. A = A + u1*v1^T + u2*v2^T
 *   2. x = x + beta*A^T*y + z
 *   3. w = w + alpha*A*x
 *
 * A is n x n row-major. All vectors have n elements.
 */

    .text
    .globl gemver
    .type gemver, @function

    /*
     * System V x86-64 calling convention for this function:
     * %rdi = n
     * %rsi = alpha
     * %rdx = beta
     * %rcx = A
     * %r8  = u1
     * %r9  = v1
     * %stack[0] = u2
     * %stack[1] = v2
     * %stack[2] = w
     * %stack[3] = x
     * %stack[4] = y
     * %stack[5] = z
     */

gemver:
    /* Save callee-saved registers we will use */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    /* Load stack arguments */
    /* At this point, RSP points to the saved %r8 (after 8 pushes: rbp, rbx, r12, r13, r14, r15, r11, r10, r9, r8 — wait let me recount */
    
    /* Let me recalculate. After pushq %rbp, movq %rsp, %rbp, then 9 more pushes (rbx, r12, r13, r14, r15, r11, r10, r9, r8)
       So RSP has moved down by 10*8 = 80 bytes from original.
       Original stack layout (before our pushes, with RBP pointing to return addr):
       [RBP+0]  = return address
       [RBP+8]  = u2 (6th arg, passed on stack)
       [RBP+16] = v2
       [RBP+24] = w
       [RBP+32] = x
       [RBP+40] = y
       [RBP+48] = z
       
       After pushq %rbp and movq %rsp,%rbp, %rbp points to the saved old rbp.
       Then we push 9 more registers, so RSP is at original_RSP - 80.
       The old RSP (when we entered) = RBP_enter + 8 (since return addr is at RBP_enter).
       Wait, this is getting confusing. Let me just save all args to local variables first.
    */

    /* Actually, let me redo the prologue more carefully */
    /* I'll pop everything back and start fresh */
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    /* Now I'm back to the original state. Let me do a cleaner prologue. */

    /* Clean prologue: save all callee-saved regs we need */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp          /* 32 bytes for locals */
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    /* r8 and r9 are caller-saved, but we need to preserve them since they hold args */
    pushq   %r9
    pushq   %r8

    /* 
     * Now let's figure out where the stack args are.
     * When we entered gemver:
     *   %rsp pointed to u2 (first stack arg)
     * After pushq %rbp: rsp -= 8
     * After movq %rsp, %rbp: rbp = rsp
     * After subq $32, %rsp: rsp -= 32
     * After 10 pushes (rbx, r12, r13, r14, r15, r11, r10, r9, r8): rsp -= 80
     *
     * Total offset from entry RSP to current RSP: 8 + 32 + 80 = 120
     * So entry_RSP = current_RSP + 120
     * u2 was at entry_RSP + 0
     * v2 at entry_RSP + 8
     * w at entry_RSP + 16
     * x at entry_RSP + 24
     * y at entry_RSP + 32
     * z at entry_RSP + 40
     *
     * But we saved r8 and r9 on stack, so let's recover them from the stack:
     * The pushed values are at:
     * [RSP+0]  = r8  (last pushed, on top)
     * [RSP+8]  = r9
     * [RSP+16] = r10
     * [RSP+24] = r11
     * [RSP+32] = r15
     * [RSP+40] = r14
     * [RSP+48] = r13
     * [RSP+56] = r12
     * [RSP+64] = rbx
     *
     * Wait, push order: rbx first, then r12, r13, r14, r15, r11, r10, r9, r8
     * So r8 is at RSP+0, r9 at RSP+8, r10 at RSP+16, r11 at RSP+24,
     *    r15 at RSP+32, r14 at RSP+40, r13 at RSP+48, r12 at RSP+56, rbx at RSP+64
    */

    /* Recover r8 and r9 (u1 and v1) */
    movq    0(%rsp), %r8        /* u1 */
    movq    8(%rsp), %r9        /* v1 */

    /* Now load stack args. 
     * Entry RSP = current RSP + 64 (from pushes) + 32 (sub) + 8 (rbp push) = RSP + 104
     * Wait: we did push rbp (1), sub 32, then pushed 9 regs (rbx,r12,r13,r14,r15,r11,r10,r9,r8) = 9 pushes
     * Total from entry: 8 (rbp) + 32 (sub) + 9*8 (pushes) = 8 + 32 + 72 = 112
     * So entry_RSP = RSP + 112
    */
    movq    112(%rsp), %r10     /* u2 */
    movq    120(%rsp), %r11     /* v2 */
    movq    128(%rsp), %r12     /* w */
    movq    136(%rsp), %r13     /* x */
    movq    144(%rsp), %r14     /* y */
    movq    152(%rsp), %r15     /* z */

    /* Now we have:
     * %rdi = n
     * %rsi = alpha
     * %rdx = beta
     * %rcx = A
     * %r8  = u1
     * %r9  = v1
     * %r10 = u2
     * %r11 = v2
     * %r12 = w
     * %r13 = x
     * %r14 = y
     * %r15 = z
    */

    /* Step 1: A = A + u1*v1^T + u2*v2^T */
    /* For each i in 0..n-1:
         u1i = u1[i]
         u2i = u2[i]
         For each j in 0..n-1:
             A[i*n+j] += u1i*v1[j] + u2i*v2[j]
     */

    /* If n == 0, nothing to do, but n >= 1 per spec */

    /* Check if n == 0 just in case */
    cmpq    $0, %rdi
    je      .Lend_all

    /* Loop over rows i */
    .Lrow_loop:
    movq    %rdi, %rax          /* i = 0 */

    .Lrow_inner:
    cmpq    %rdi, %rax          /* if i >= n, done */
    jge     .Lend_all

    /* Load u1[i] and u2[i] */
    lea     (%r8, %rax, 8), %r11    /* &u1[i] */
    lea     (%r10, %rax, 8), %r10   /* &u2[i] — wait, r10 IS u2 base. Let me use different regs */

    /* Let me reorganize: use temporary registers */
    /* I'll use %r11, %r12, %r13, %r14, %r15 for temporaries but I've loaded w,x,y,z into r12,r13,r14,r15.
       Let me save w, x, y, z to the stack local area.
    */

    /* Actually, let me just redo this more carefully with a simpler approach.
       I'll spill some registers to the stack.
    */

    /* Let me restart the computation part with cleaner register allocation.
       I'll save w, x, y, z to memory and use registers for temps.
    */

    /* Save w, x, y, z to local memory */
    movq    %r12, -8(%rbp)       /* w */
    movq    %r13, -16(%rbp)      /* x */
    movq    %r14, -24(%rbp)      /* y */
    movq    %r15, -32(%rbp)      /* z */

    /* Now free registers: r12, r13, r14, r15 are available
       Keep: rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=u1, r9=v1, r10=u2, r11=v2
    */

    /* Step 1: Update A */
    movq    $0, %r12             /* row counter i */

    .Lstep1_row:
    cmpq    %rdi, %r12
    jge     .Lstep1_done

    /* Load u1[i] and u2[i] */
    movsd   (%r8, %r12, 8), %xmm0    /* u1[i] */
    movsd   (%r10, %r12, 8), %xmm1   /* u2[i] */

    /* Column loop j */
    movq    $0, %r13             /* col counter j */
    lea     (%rcx, %r12, 8), %r14  /* &A[i*n] — wait, this is A + i*8, but we need A + i*n*8 */
    /* Correct: &A[i][0] = A + i*n*8 */
    movq    %rdi, %rax
    imulq   %r12, %rax
    lea     (%rcx, %rax, 8), %r14   /* &A[i*n] */

    .Lstep1_col:
    cmpq    %rdi, %r13
    jge     .Lstep1_row_done

    /* A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] */
    movsd   (%r14, %r13, 8), %xmm2  /* A[i*n+j] */
    movsd   (%r9, %r13, 8), %xmm3   /* v1[j] */
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4            /* u1[i]*v1[j] */
    addsd   %xmm4, %xmm2            /* A += u1[i]*v1[j] */

    movsd   (%r11, %r13, 8), %xmm3  /* v2[j] */
    movapd  %xmm1, %xmm4
    mulsd   %xmm3, %xmm4            /* u2[i]*v2[j] */
    addsd   %xmm4, %xmm2            /* A += u2[i]*v2[j] */

    movsd   %xmm2, (%r14, %r13, 8)  /* Store back */

    incq    %r13
    jmp     .Lstep1_col

    .Lstep1_row_done:
    incq    %r12
    jmp     .Lstep1_row

    .Lstep1_done:

    /* Step 2: x = x + beta * A^T * y + z */
    /* For each i in 0..n-1:
         sum = 0
         For each j in 0..n-1:
             sum += A[j*n + i] * y[j]   (since A^T[i][j] = A[j][i])
         x[i] = x[i] + beta*sum + z[i]
    */

    movq    $0, %r12             /* row i for x */

    .Lstep2_row:
    cmpq    %rdi, %r12
    jge     .Lstep2_done

    /* Compute dot product of A^T[:,i] and y, which is sum_j A[j*n+i]*y[j] */
    xorpd   %xmm0, %xmm0         /* accumulator */

    movq    $0, %r13             /* j */

    .Lstep2_dot:
    cmpq    %rdi, %r13
    jge     .Lstep2_dot_done

    /* A[j*n + i] */
    movq    %rdi, %rax
    imulq   %r13, %rax           /* rax = j*n */
    addq    %r12, %rax           /* rax = j*n + i */
    movsd   (%rcx, %rax, 8), %xmm1  /* A[j*n+i] */
    movsd   (%r14, %r13, 8), %xmm2  /* y[j] */  — wait, y is in memory at -24(%rbp)
    
    /* I need y pointer. Let me load it */
    /* y = *(−24(%rbp)) which is the pointer to y array */
    movq    -24(%rbp), %r15      /* y pointer */
    movsd   (%r15, %r13, 8), %xmm2  /* y[j] */
    
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    incq    %r13
    jmp     .Lstep2_dot

    .Lstep2_dot_done:

    /* x[i] = x[i] + beta * sum + z[i] */
    /* x pointer */
    movq    -16(%rbp), %r15      /* x pointer */
    /* z pointer */
    movq    -32(%rbp), %r11      /* z pointer */

    movsd   (%r15, %r12, 8), %xmm1  /* x[i] */
    mulsd   %rdx, %xmm0           /* beta * sum */ — wait, rdx holds beta as a pointer? No, beta is a double.
    
    /* Problem: rdx was the pointer to beta in the original calling convention? No!
       In System V, the first 6 args go in registers:
       arg1 (n) = rdi (long/int)
       arg2 (alpha) = rsi (double, passed in XMM0 actually!)
       arg3 (beta) = rdx (double, passed in XMM1 actually!)
       arg4 (A) = rcx
       arg5 (u1) = r8
       arg6 (v1) = r9
       
       Wait, I made a mistake. Double arguments are passed in XMM registers, not general-purpose!
       Let me re-examine the System V ABI for x86-64 Linux.
       
       For System V AMD64 ABI:
       - Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
       - Floating point args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5
       
       So:
       n (long) → rdi
       alpha (double) → xmm0
       beta (double) → xmm1
       A (pointer) → rdx  ← NOT rdx for beta!
       u1 (pointer) → rcx
       v1 (pointer) → r8
       
       I had the argument mapping wrong! Let me fix this.
    */

    /* I need to restart with correct register assignments. Let me pop and redo. */

    /* Let me just continue and fix the alpha/beta/pointer issues. 
       I realize I need to reload the correct values. Let me pop the stack args 
       and the saved xmm values... but I didn't save xmm0 and xmm1 (alpha, beta).
       
       This is a problem. Let me restructure the entire function.
    */

    .Lredo:
    /* I'll jump to a fresh start by reloading everything from the original stack frame.
       But I've corrupted the stack. Let me just rewrite from the top.
       
       Actually, let me pop everything and start over with correct conventions.
    */
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    addq    $32, %rsp
    popq    %rbp

    /* Now I'm back to the state right at function entry.
       Registers:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rdx = A
       rcx = u1
       r8 = v1
       Stack (from RSP+0):
       [RSP+0] = u2
       [RSP+8] = v2
       [RSP+16] = w
       [RSP+24] = x
       [RSP+32] = y
       [RSP+40] = z
    */

    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp           /* locals */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    /* Save alpha and beta from xmm0, xmm1 to local memory */
    movsd   %xmm0, -8(%rbp)     /* alpha */
    movsd   %xmm1, -16(%rbp)    /* beta */

    /* Load stack args */
    /* Entry RSP = current RSP + 6 (pushes: rbx,r12,r13,r14,r15,r11,r10) * 8 + 48 (sub) + 8 (rbp push)
       = current RSP + 48 + 48 + 8 = current RSP + 104
       Wait: 7 pushes = 56 bytes, plus sub 48, plus rbp push 8 = 112
    */
    movq    112(%rsp), %r10     /* u2 */
    movq    120(%rsp), %r11     /* v2 */
    movq    128(%rsp), %r12     /* w */
    movq    136(%rsp), %r13     /* x */
    movq    144(%rsp), %r14     /* y */
    movq    152(%rsp), %r15     /* z */

    /* Now:
       rdi = n
       rdx = A
       rcx = u1
       r8 = v1
       r10 = u2
       r11 = v2
       r12 = w
       r13 = x
       r14 = y
       r15 = z
       -8(%rbp) = alpha
       -16(%rbp) = beta
    */

    /* Check n */
    cmpq    $0, %rdi
    je      .Lend_all

    /* ================================================================
       Step 1: A = A + u1*v1^T + u2*v2^T
       For each i in [0, n):
         u1i = u1[i], u2i = u2[i]
         For each j in [0, n):
           A[i*n+j] += u1i*v1[j] + u2i*v2[j]
       ================================================================ */
    movq    $0, %rax            /* row i */

    .Ls1_row:
    cmpq    %rdi, %rax
    jge     .Ls1_done

    /* Load u1[i] and u2[i] */
    movsd   (%rcx, %rax, 8), %xmm0    /* u1[i] */
    movsd   (%r10, %rax, 8), %xmm1   /* u2[i] */

    /* Compute &A[i][0] = A + i*n*8 */
    movq    %rdi, %r11
    imulq   %rax, %r11
    lea     (%rdx, %r11, 8), %r11     /* &A[i*n] */

    movq    $0, %rbx            /* col j */

    .Ls1_col:
    cmpq    %rdi, %rbx
    jge     .Ls1_row_done

    /* A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] */
    movsd   (%r11, %rbx, 8), %xmm2   /* A[i*n+j] */
    
    /* u1[i]*v1[j] */
    movapd  %xmm0, %xmm3
    movsd   (%r8, %rbx, 8), %xmm4    /* v1[j] */
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    /* u2[i]*v2[j] */
    movapd  %xmm1, %xmm3
    movsd   (%r11, %rbx, 8), %xmm3   /* wait, I need v2[j], not A[i*n+j] again */
    /* Let me redo: v2 is at r11? No, r11 is now the row pointer. v2 is at... I need a different register.
       v2 base is in... I had v2 in a register. Let me check: I don't have v2 in a register currently.
       v2 was at stack offset 120(%rsp) which I loaded into... no, I loaded it but didn't keep it.
       Let me load v2 from stack.
    */
    movq    120(%rsp), %r11          /* v2 — but r11 holds the row pointer! */
    
    /* I'm overwriting r11. Let me use a different approach. */
    
    /* Let me use the local stack for the row pointer too. This is getting messy.
       Let me use a cleaner register allocation. */
    
    /* Let me restart once more with a really clean approach. I'll be very careful. */
    jmp     .Lend_all   /* temporary - will be replaced */

    /* I realize I keep making mistakes. Let me write this very carefully from scratch. */

.Lfresh:
    /* I'll pop back to entry and write clean code */
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    addq    $48, %rsp
    popq    %rbp

    /* Back at function entry:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rdx = A (double *)
       rcx = u1 (const double *)
       r8 = v1 (const double *)
       [rsp+0] = u2
       [rsp+8] = v2
       [rsp+16] = w
       [rsp+24] = x
       [rsp+32] = y
       [rsp+40] = z
    */

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp            /* 64 bytes of local space */

    /* Save callee-saved: rbx, r12, r13, r14, r15 */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save alpha and beta */
    movsd   %xmm0, -8(%rbp)      /* alpha */
    movsd   %xmm1, -16(%rbp)     /* beta */

    /* Load stack arguments */
    /* Current RSP = entry_RSP - 8 (rbp) - 64 (sub) - 5*8 (pushes) = entry_RSP - 112
       So entry_RSP = RSP + 112
    */
    movq    112(%rsp), %r12       /* u2 */
    movq    120(%rsp), %r13       /* v2 */
    movq    128(%rsp), %r14       /* w */
    movq    136(%rsp), %r15       /* x */
    /* y and z: I need them too but I'm out of callee-saved registers.
       Let me save y and z to local memory. */
    movq    144(%rsp), -24(%rbp)  /* y */
    movq    152(%rsp), -32(%rbp)  /* z */

    /* Now my register map:
       rdi = n
       rdx = A
       rcx = u1
       r8  = v1
       r12 = u2
       r13 = v2
       r14 = w
       r15 = x
       -8(%rbp) = alpha
       -16(%rbp) = beta
       -24(%rbp) = y (pointer)
       -32(%rbp) = z (pointer)
       
       Available: rax, rbp, rsi, rdi, rdx, rcx, r8, r9, r10, r11, rbx
       (rbx is saved but I can use the popped copy... no, I pushed it, so the original rbx is on stack.
        I can use rbx since it's my register to use, I just need to restore it before return.)
    */

    /* Check n >= 1 */
    cmpq    $0, %rdi
    je      .Ldone

    /* ============================================================
       STEP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
       for i = 0..n-1, j = 0..n-1
       ============================================================ */
    xorq    %rax, %rax            /* i = 0 */

    .Ls1_i:
    cmpq    %rdi, %rax
    jge     .Ls1_end

    /* u1i = u1[i], u2i = u2[i] */
    movsd   (%rcx, %rax, 8), %xmm0    /* u1[i] */
    movsd   (%r12, %rax, 8), %xmm1   /* u2[i] */

    /* row_ptr = A + i*n*8 */
    movq    %rdi, %r11
    imulq   %rax, %r11
    lea     (%rdx, %r11, 8), %r11     /* r11 = &A[i*n] */

    xorq    %rbx, %rbx            /* j = 0 */

    .Ls1_j:
    cmpq    %rdi, %rbx
    jge     .Ls1_i_done

    /* temp = A[i*n+j] */
    movsd   (%r11, %rbx, 8), %xmm2

    /* temp += u1[i] * v1[j] */
    movapd  %xmm0, %xmm3
    movsd   (%r8, %rbx, 8), %xmm4     /* v1[j] */
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    /* temp += u2[i] * v2[j] */
    movapd  %xmm1, %xmm3
    movsd   (%r13, %rbx, 8), %xmm4     /* v2[j] */
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    /* A[i*n+j] = temp */
    movsd   %xmm2, (%r11, %rbx, 8)

    incq    %rbx
    jmp     .Ls1_j

    .Ls1_i_done:
    incq    %rax
    jmp     .Ls1_i

    .Ls1_end:

    /* ============================================================
       STEP 2: x[i] = x[i] + beta * (A^T * y)[i] + z[i]
       (A^T * y)[i] = sum_j A[j*n+i] * y[j]
       ============================================================ */
    xorq    %rax, %rax            /* i = 0 */
    movq    -24(%rbp), %r11       /* y pointer */

    .Ls2_i:
    cmpq    %rdi, %rax
    jge     .Ls2_end

    /* acc = 0 */
    xorpd   %xmm0, %xmm0

    xorq    %rbx, %rbx            /* j = 0 */

    .Ls2_j:
    cmpq    %rdi, %rbx
    jge     .Ls2_j_done

    /* A[j*n + i] */
    movq    %rdi, %r11
    imulq   %rbx, %r11
    addq    %rax, %r11
    movsd   (%rdx, %r11, 8), %xmm1    /* A[j*n+i] */
    
    /* y[j] */
    movq    -24(%rbp), %r11
    movsd   (%r11, %rbx, 8), %xmm2    /* y[j] */

    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    incq    %rbx
    jmp     .Ls2_j

    .Ls2_j_done:

    /* x[i] = x[i] + beta * acc + z[i] */
    movsd   -16(%rbp), %xmm1       /* beta */
    mulsd   %xmm1, %xmm0           /* beta * acc */
    
    movq    %r15, %r11             /* x pointer */
    movsd   (%r11, %rax, 8), %xmm1 /* x[i] */
    addsd   %xmm0, %xmm1
    addsd   (%r11, %rax, 8), %xmm1 — wait, I already loaded x[i]. Let me add z[i].
    
    /* Fix: x[i] + beta*acc + z[i] */
    movq    -32(%rbp), %r11        /* z pointer */
    movsd   (%r11, %rax, 8), %xmm2 /* z[i] */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r15, %rax, 8) /* store x[i] */

    incq    %rax
    jmp     .Ls2_i

    .Ls2_end:

    /* ============================================================
       STEP 3: w[i] = w[i] + alpha * (A * x)[i]
       (A * x)[i] = sum_j A[i*n+j] * x[j]
       ============================================================ */
    xorq    %rax, %rax            /* i = 0 */

    .Ls3_i:
    cmpq    %rdi, %rax
    jge     .Ls3_end

    /* acc = 0 */
    xorpd   %xmm0, %xmm0

    /* row_ptr = A + i*n*8 */
    movq    %rdi, %r11
    imulq   %rax, %r11
    lea     (%rdx, %r11, 8), %r11     /* &A[i*n] */

    xorq    %rbx, %rbx            /* j = 0 */

    .Ls3_j:
    cmpq    %rdi, %rbx
    jge     .Ls3_j_done

    /* A[i*n+j] * x[j] */
    movsd   (%r11, %rbx, 8), %xmm1    /* A[i*n+j] */
    movsd   (%r15, %rbx, 8), %xmm2    /* x[j] */
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    incq    %rbx
    jmp     .Ls3_j

    .Ls3_j_done:

    /* w[i] = w[i] + alpha * acc */
    movsd   -8(%rbp), %xmm1        /* alpha */
    mulsd   %xmm1, %xmm0           /* alpha * acc */
    movsd   (%r14, %rax, 8), %xmm1 /* w[i] */
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14, %rax, 8) /* store w[i] */

    incq    %rax
    jmp     .Ls3_i

    .Ls3_end:

.Ldone:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

    .size gemver, .-gemver

Wait, I have bugs in my code. Let me rewrite it completely and correctly.

