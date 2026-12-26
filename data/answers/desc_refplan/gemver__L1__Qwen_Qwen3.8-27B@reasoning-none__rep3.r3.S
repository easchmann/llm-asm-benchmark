/*
 * gemver: x86-64, AT&T syntax, System V calling convention, Linux.
 * Uses AVX (256-bit) floating-point instructions.
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 */

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    /* Prologue */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save n */
    movq    %rdi, %r13          /* r13 = n */

    /* Load w, x, y, z from stack (5 pushes = 40 bytes) */
    /* At entry: rsp points to pushed rbx. The arguments w, x, y, z are at
       8(%rsp) after the push of rbx? No.
       
       Let's trace the stack carefully.
       Entry:
       [rsp+0] = return addr
       [rsp+8] = w
       [rsp+16] = x
       [rsp+24] = y
       [rsp+32] = z
       
       pushq %rbx -> [rsp] = rbx_old, rsp = rsp-8
       pushq %r12 -> [rsp] = r12_old, rsp = rsp-8
       pushq %r13 -> [rsp] = r13_old, rsp = rsp-8
       pushq %r14 -> [rsp] = r14_old, rsp = rsp-8
       pushq %r15 -> [rsp] = r15_old, rsp = rsp-8
       
       Total offset from original rsp: 40 bytes.
       So w is at [orig_rsp + 8] = [cur_rsp + 40 + 8] = [cur_rsp + 48]
       x is at [orig_rsp + 16] = [cur_rsp + 40 + 16] = [cur_rsp + 56]
       y is at [orig_rsp + 24] = [cur_rsp + 40 + 24] = [cur_rsp + 64]
       z is at [orig_rsp + 32] = [cur_rsp + 40 + 32] = [cur_rsp + 72]
    */
    movq    48(%rsp), %r12      /* r12 = w */
    movq    56(%rsp), %rbx      /* rbx = x */
    movq    64(%rsp), %r14      /* r14 = y */
    movq    72(%rsp), %r15      /* r15 = z */

    /*
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
     * We need to preserve v1 (rcx) and v2 (r9) because we use rcx as a loop counter later?
     * Actually, we can just use r10 and r11 as loop counters or save pointers.
     * Let's save v1 and v2 in r10 and r11 temporarily? 
     * Wait, r10 and r11 are caller-saved. We can use them freely.
     * Let's assign:
     * r10 = v1 pointer
     * r11 = v2 pointer
     * But we also need a row pointer.
     * Let's use r10 for v1, r11 for v2, and calculate row pointer on the fly or in rax/r10?
     * Actually, let's just save v1 and v2 in r10 and r11.
     */
    movq    %rcx, %r10          /* r10 = v1 */
    movq    %r9, %r11           /* r11 = v2 */

    /* Outer loop for i */
    movq    $0, %rax            /* rax = i */
    cmpq    %r13, %rax
    jge     .Lstep1_done

.Lstep1_outer:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%rax,8), %xmm2   /* u1[i] */
    vmovsd  (%r8,%rax,8), %xmm3    /* u2[i] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = u1[i] */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = u2[i] */

    /* Compute row pointer: A + i*n*8 */
    movq    %rax, %r10
    imulq   %r13, %r10          /* r10 = i*n */
    leaq    (%rsi,%r10,8), %r10 /* r10 = &A[i][0] */

    /* Inner loop for j */
    movq    $0, %rcx            /* rcx = j */
    cmpq    %r13, %rcx
    jge     .Lstep1_inner_done

.Lstep1_inner:
    /* Check if we can process 4 elements */
    movq    %rcx, %r11
    addq    $4, %r11
    cmpq    %r13, %r11
    jge     .Lstep1_vec

    /* Scalar tail */
    jmp     .Lstep1_scalar_tail

.Lstep1_vec:
    /* Load 4 elements from A row starting at rcx */
    vmovupd (%r10,%rcx,8), %ymm4    /* ymm4 = A[i][rcx..rcx+3] */

    /* Load 4 elements from v1 starting at rcx */
    vmovupd (%r10,%rcx,8), %ymm5    /* ERROR: r10 is A row ptr. v1 is in r10? No, r10 was v1, now overwritten. */
    /* Wait, I saved v1 in r10. Then I overwrote r10 with the A row pointer. */
    /* I need to save v1 and v2 in registers that I don't overwrite for row ptr. */
    /* Let's use r14 for y? No, r14 is y. */
    /* Let's re-plan registers for Step 1. */
    /* rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2 */
    /* I need to keep v1 and v2. Let's save them in r10 and r11. */
    /* Then use rax for i, and compute row ptr in a temp register like r12? No r12 is w. */
    /* I can compute row ptr in rax? No, rax is i. */
    /* I can use r14? No, r14 is y. */
    /* I can use r15? No, r15 is z. */
    /* I can use rbx? No, rbx is x. */
    /* I can use rdi? Caller saved. */
    /* I can use rsi? No, rsi is A. */
    /* I can use rdx? No, rdx is u1. */
    /* I can use rcx? No, rcx is v1 (saved in r10). */
    /* I can use r8? No, r8 is u2. */
    /* I can use r9? No, r9 is v2 (saved in r11). */
    /* So I have no general purpose registers left for the row pointer! */
    /* I need to be more careful. */
    
    /* Let's restart Step 1 register allocation. */
    /* n is in r13. */
    /* A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9. */
    /* w in r12, x in rbx, y in r14, z in r15. */
    
    /* In Step 1, I need to iterate i and j. */
    /* I need to keep v1 and v2 pointers. */
    /* Let's save v1 in r10, v2 in r11. */
    /* I need a register for the row pointer of A. */
    /* I can compute it and store it in a register that is not used for loop counters. */
    /* Loop counters: i (rax), j (rcx). */
    /* I can use r14 for row ptr? No, r14 is y. */
    /* I can use r15 for row ptr? No, r15 is z. */
    /* I can use rbx for row ptr? No, rbx is x. */
    /* I can use r12 for row ptr? No, r12 is w. */
    /* I can use rdi? It is caller saved, so I can use it. */
    /* Let's use rdi for the A row pointer. */
    
    /* Correction in Step 1: */
    /* Save v1 in r10, v2 in r11. */
    /* Use rdi for A row pointer. */
    /* Use rax for i, rcx for j. */

    /* Let's rewrite Step 1 completely. */
    /* I will jump to a corrected implementation below. */
    jmp .Lstep1_fixed

.Lstep1_done:
    /* End step 1 */

    /*
     * Step 2: x[c] += beta * sum_r A[r][c] * y[r]
     * r14 = y, rbx = x, r13 = n, rsi = A
     */
    movq    $0, %rax            /* rax = r (row of A) */

.Lstep2_outer:
    cmpq    %r13, %rax
    jge     .Lstep2_done

    /* Load y[r] and compute beta * y[r] */
    vmovsd  (%r14,%rax,8), %xmm2    /* y[r] */
    vmulsd  %xmm1, %xmm2            /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm2      /* ymm2 = beta*y[r] broadcast */

    /* Compute row pointer */
    movq    %rax, %rdi
    imulq   %r13, %rdi          /* rdi = r*n */
    leaq    (%rsi,%rdi,8), %rdi /* rdi = &A[r][0] */

    /* Column loop */
    movq    $0, %rcx            /* rcx = c */

.Lstep2_inner:
    cmpq    %r13, %rcx
    jge     .Lstep2_inner_done

    /* Check for vector */
    movq    %rcx, %r10
    addq    $4, %r10
    cmpq    %r13, %r10
    jge     .Lstep2_vec

    /* Scalar */
    jmp     .Lstep2_scalar

.Lstep2_vec:
    /* Load 4 A[r][c..c+3] */
    vmovupd (%rdi,%rcx,8), %ymm4

    /* Multiply by ymm2 (beta*y[r]) */
    vmulpd  %ymm2, %ymm4, %ymm4

    /* Load 4 x[c..c+3] */
    vmovupd (%rbx,%rcx,8), %ymm5

    /* Add */
    vaddpd  %ymm4, %ymm5, %ymm5

    /* Store back */
    vmovupd %ymm5, (%rbx,%rcx,8)

    addq    $4, %rcx
    jmp     .Lstep2_inner

.Lstep2_scalar:
    /* Scalar tail */
    vmovsd  (%rdi,%rcx,8), %xmm4    /* A[r][c] */
    vmulsd  %xmm2, %xmm4, %xmm4     /* A[r][c] * beta*y[r] */
    vmovsd  (%rbx,%rcx,8), %xmm5    /* x[c] */
    vaddsd  %xmm4, %xmm5, %xmm5     /* x[c] + product */
    vmovsd  %xmm5, (%rbx,%rcx,8)    /* Store */

    addq    $1, %rcx
    jmp     .Lstep2_inner

.Lstep2_inner_done:
    addq    $1, %rax
    jmp     .Lstep2_outer

.Lstep2_done:
    /* End step 2 */

    /*
     * Step 3: x[c] += z[c] for all c
     * rbx = x, r15 = z
     */
    movq    $0, %rax            /* rax = c */

.Lstep3_loop:
    cmpq    %r13, %rax
    jge     .Lstep3_done

    /* Check for vector */
    movq    %rax, %r10
    addq    $4, %r10
    cmpq    %r13, %r10
    jge     .Lstep3_vec

    /* Scalar */
    jmp     .Lstep3_scalar

.Lstep3_vec:
    vmovupd (%r15,%rax,8), %ymm2    /* z[c..c+3] */
    vmovupd (%rbx,%rax,8), %ymm3    /* x[c..c+3] */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)

    addq    $4, %rax
    jmp     .Lstep3_loop

.Lstep3_scalar:
    vmovsd  (%r15,%rax,8), %xmm2    /* z[c] */
    vmovsd  (%rbx,%rax,8), %xmm3    /* x[c] */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%rax,8)

    addq    $1, %rax
    jmp     .Lstep3_loop

.Lstep3_done:
    /* End step 3 */

    /*
     * Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
     * r12 = w, rbx = x, rsi = A, r13 = n
     */
    movq    $0, %rax            /* rax = i */

.Lstep4_outer:
    cmpq    %r13, %rax
    jge     .Lstep4_done

    /* Compute row pointer */
    movq    %rax, %rdi
    imulq   %r13, %rdi          /* rdi = i*n */
    leaq    (%rsi,%rdi,8), %rdi /* rdi = &A[i][0] */

    /* Initialize dot product accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2        /* ymm2 = 0 (all 4 lanes) */

    movq    $0, %rcx            /* rcx = j */

.Lstep4_dot:
    cmpq    %r13, %rcx
    jge     .Lstep4_dot_done

    /* Check for vector */
    movq    %rcx, %r10
    addq    $4, %r10
    cmpq    %r13, %r10
    jge     .Lstep4_dot_vec

    /* Scalar */
    jmp     .Lstep4_dot_scalar

.Lstep4_dot_vec:
    vmovupd (%rdi,%rcx,8), %ymm3    /* A[i][j..j+3] */
    vmovupd (%rbx,%rcx,8), %ymm4    /* x[j..j+3] */
    vmulpd  %ymm3, %ymm4, %ymm4     /* A[i][j..j+3] * x[j..j+3] */
    vaddpd  %ymm4, %ymm2, %ymm2     /* Accumulate */

    addq    $4, %rcx
    jmp     .Lstep4_dot

.Lstep4_dot_scalar:
    vmovsd  (%rdi,%rcx,8), %xmm3    /* A[i][j] */
    vmovsd  (%rbx,%rcx,8), %xmm4    /* x[j] */
    vmulsd  %xmm3, %xmm4, %xmm4     /* A[i][j] * x[j] */
    /* Add to lane 0 of ymm2 */
    vaddsd  %xmm4, %xmm2, %xmm2     /* Add to lower 64 bits of ymm2 */

    addq    $1, %rcx
    jmp     .Lstep4_dot

.Lstep4_dot_done:
    /* Reduce ymm2 to a single scalar: sum of all 4 lanes */
    vextractf128 $1, %ymm2, %xmm3    /* xmm3 = upper 128 bits = [c, d] */
    vextractf128 $0, %ymm2, %xmm4    /* xmm4 = lower 128 bits = [a, b] */

    /* Add a+b: use vaddpd to add [a,b] + [c,d] = [a+c, b+d] */
    vaddpd  %xmm3, %xmm4, %xmm4      /* xmm4 = [a+c, b+d] */

    /* Now sum the two elements in xmm4 */
    vpermilpd $1, %xmm4, %xmm5       /* xmm5 = [b+d, a+c] */
    vaddpd    %xmm4, %xmm5, %xmm5    /* xmm5 = [a+c+b+d, b+d+a+c] */
    
    /* xmm5 lower 64 bits is the sum */
    vmovsd    %xmm5, %xmm5           /* This is a no-op, just to be explicit? No, vmovsd from xmm to xmm is not valid if sizes differ? vmovsd is 64-bit. */
    /* Actually, we just need the lower 64 bits. vmovsd moves 64 bits. */
    /* Let's use vextractf64x2 or just use the lower part. */
    /* The result is in the lower 64 bits of xmm5. */
    
    /* w[i] += alpha * dot */
    vmulsd    %xmm0, %xmm5, %xmm5    /* alpha * dot */
    vmovsd    (%r12,%rax,8), %xmm3   /* w[i] */
    vaddsd    %xmm5, %xmm3, %xmm3    /* w[i] + alpha*dot */
    vmovsd    %xmm3, (%r12,%rax,8)   /* Store */

    addq    $1, %rax
    jmp     .Lstep4_outer

.Lstep4_done:
    /* End step 4 */

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    /* Corrected Step 1 */
.Lstep1_fixed:
    movq    %rcx, %r10          /* r10 = v1 */
    movq    %r9, %r11           /* r11 = v2 */
    
    movq    $0, %rax            /* rax = i */
    cmpq    %r13, %rax
    jge     .Lstep1_done

.Lstep1_outer_fixed:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%rax,8), %xmm2   /* u1[i] */
    vmovsd  (%r8,%rax,8), %xmm3    /* u2[i] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = u1[i] */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = u2[i] */

    /* Compute row pointer in rdi */
    movq    %rax, %rdi
    imulq   %r13, %rdi          /* rdi = i*n */
    leaq    (%rsi,%rdi,8), %rdi /* rdi = &A[i][0] */

    /* Inner loop for j */
    movq    $0, %rcx            /* rcx = j */
    cmpq    %r13, %rcx
    jge     .Lstep1_inner_done_fixed

.Lstep1_inner_fixed:
    /* Check if we can process 4 elements */
    movq    %rcx, %r14
    addq    $4, %r14
    cmpq    %r13, %r14
    jge     .Lstep1_vec_fixed

    /* Scalar tail */
    jmp     .Lstep1_scalar_tail_fixed

.Lstep1_vec_fixed:
    /* Load 4 elements from A row starting at rcx */
    vmovupd (%rdi,%rcx,8), %ymm4    /* ymm4 = A[i][rcx..rcx+3] */

    /* Load 4 elements from v1 starting at rcx */
    vmovupd (%r10,%rcx,8), %ymm5    /* ymm5 = v1[rcx..rcx+3] */
    vmulpd  %ymm2, %ymm5, %ymm5     /* ymm5 = u1[i] * v1[rcx..rcx+3] */
    vaddpd  %ymm4, %ymm5, %ymm5     /* ymm5 = A[i][...] + u1[i]*v1[...] */

    /* Load 4 elements from v2 starting at rcx */
    vmovupd (%r11,%rcx,8), %ymm6    /* ymm6 = v2[rcx..rcx+3] */
    vmulpd  %ymm3, %ymm6, %ymm6     /* ymm6 = u2[i] * v2[rcx..rcx+3] */
    vaddpd  %ymm5, %ymm6, %ymm6     /* ymm6 = (A + u1v1) + u2v2 */

    /* Store back */
    vmovupd %ymm6, (%rdi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lstep1_inner_fixed

.Lstep1_scalar_tail_fixed:
    /* Scalar tail */
    /* Process one element at a time */
    vmovsd  (%rdi,%rcx,8), %xmm4    /* A[i][j] */
    vmulsd  (%r10,%rcx,8), %xmm2    /* u1[i] * v1[j] */
    vaddsd  %xmm4, %xmm2, %xmm2     /* A[i][j] + u1[i]*v1[j] */
    
    vmulsd  (%r11,%rcx,8), %xmm3    /* u2[i] * v2[j] */
    vaddsd  %xmm2, %xmm3, %xmm3     /* (A + u1v1) + u2v2 */
    
    vmovsd  %xmm3, (%rdi,%rcx,8)    /* Store */

    addq    $1, %rcx
    jmp     .Lstep1_inner_fixed

.Lstep1_inner_done_fixed:
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Lstep1_outer_fixed
    jmp     .Lstep1_done

    .size  gemver, .-gemver
