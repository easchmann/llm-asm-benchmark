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
    movq    48(%rsp), %r12      /* r12 = w */
    movq    56(%rsp), %rbx      /* rbx = x */
    movq    64(%rsp), %r14      /* r14 = y */
    movq    72(%rsp), %r15      /* r15 = z */

    /*
     * Register map:
     * r13 = n
     * rsi = A
     * rdx = u1
     * rcx = v1 (also used as loop counter in some places, so save)
     * r8  = u2
     * r9  = v2 (also used as loop counter, so save)
     * r12 = w
     * rbx = x
     * r14 = y
     * r15 = z
     * xmm0 = alpha
     * xmm1 = beta
     *
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * We need v1 and v2 pointers preserved. Let's save them in r10 and r11.
     * Use rdi for row pointer, rax for i, rcx for j.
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

    /* Compute row pointer in rdi */
    movq    %rax, %rdi
    imulq   %r13, %rdi          /* rdi = i*n */
    leaq    (%rsi,%rdi,8), %rdi /* rdi = &A[i][0] */

    /* Inner loop for j */
    movq    $0, %rcx            /* rcx = j */
    cmpq    %r13, %rcx
    jge     .Lstep1_inner_done

.Lstep1_inner:
    /* Check if we can process 4 elements */
    movq    %rcx, %r14
    addq    $4, %r14
    cmpq    %r13, %r14
    jge     .Lstep1_vec

    /* Scalar tail */
    jmp     .Lstep1_scalar

.Lstep1_vec:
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
    jmp     .Lstep1_inner

.Lstep1_scalar:
    /* Scalar tail */
    vmovsd  (%rdi,%rcx,8), %xmm4    /* A[i][j] */
    vmovsd  (%r10,%rcx,8), %xmm2    /* v1[j] */
    vmulsd  %xmm2, %xmm2, %xmm2     /* Wait, no. We need u1[i] * v1[j]. */
    /* Let's reload u1[i] or use a different approach. */
    /* Actually, we can use the broadcasted value? No, that's in ymm. */
    /* Let's just load u1[i] again. */
    vmovsd  (%rdx,%rax,8), %xmm2    /* u1[i] */
    vmovsd  (%r10,%rcx,8), %xmm3    /* v1[j] */
    vmulsd  %xmm2, %xmm3, %xmm3     /* u1[i] * v1[j] */
    vaddsd  %xmm3, %xmm4, %xmm4     /* A[i][j] + u1[i]*v1[j] */

    vmovsd  (%r8,%rax,8), %xmm2     /* u2[i] */
    vmovsd  (%r11,%rcx,8), %xmm3    /* v2[j] */
    vmulsd  %xmm2, %xmm3, %xmm3     /* u2[i] * v2[j] */
    vaddsd  %xmm3, %xmm4, %xmm4     /* (A + u1v1) + u2v2 */

    vmovsd  %xmm4, (%rdi,%rcx,8)    /* Store */

    addq    $1, %rcx
    jmp     .Lstep1_inner

.Lstep1_inner_done:
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Lstep1_outer

.Lstep1_done:
    /*
     * Step 2: x[c] += beta * sum_r A[r][c] * y[r]
     * r14 = y, rbx = x, r13 = n, rsi = A
     */
    movq    $0, %rax            /* rax = r (row of A) */
    cmpq    %r13, %rax
    jge     .Lstep2_done

.Lstep2_outer:
    /* Load y[r] and compute beta * y[r] */
    vmovsd  (%r14,%rax,8), %xmm2    /* y[r] */
    vmulsd  %xmm1, %xmm2, %xmm2     /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm2      /* ymm2 = beta*y[r] broadcast */

    /* Compute row pointer in rdi */
    movq    %rax, %rdi
    imulq   %r13, %rdi          /* rdi = r*n */
    leaq    (%rsi,%rdi,8), %rdi /* rdi = &A[r][0] */

    /* Column loop */
    movq    $0, %rcx            /* rcx = c */
    cmpq    %r13, %rcx
    jge     .Lstep2_inner_done

.Lstep2_inner:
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
    vmovsd  (%r14,%rax,8), %xmm5    /* y[r] */
    vmulsd  %xmm1, %xmm5, %xmm5     /* beta * y[r] */
    vmulsd  %xmm4, %xmm5, %xmm5     /* A[r][c] * beta*y[r] */
    vmovsd  (%rbx,%rcx,8), %xmm4    /* x[c] */
    vaddsd  %xmm5, %xmm4, %xmm4     /* x[c] + product */
    vmovsd  %xmm4, (%rbx,%rcx,8)    /* Store */

    addq    $1, %rcx
    jmp     .Lstep2_inner

.Lstep2_inner_done:
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Lstep2_outer

.Lstep2_done:
    /*
     * Step 3: x[c] += z[c] for all c
     * rbx = x, r15 = z
     */
    movq    $0, %rax            /* rax = c */
    cmpq    %r13, %rax
    jge     .Lstep3_done

.Lstep3_loop:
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
    /*
     * Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
     * r12 = w, rbx = x, rsi = A, r13 = n
     */
    movq    $0, %rax            /* rax = i */
    cmpq    %r13, %rax
    jge     .Lstep4_done

.Lstep4_outer:
    /* Compute row pointer in rdi */
    movq    %rax, %rdi
    imulq   %r13, %rdi          /* rdi = i*n */
    leaq    (%rsi,%rdi,8), %rdi /* rdi = &A[i][0] */

    /* Initialize dot product accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2        /* ymm2 = 0 (all 4 lanes) */

    movq    $0, %rcx            /* rcx = j */
    cmpq    %r13, %rcx
    jge     .Lstep4_dot_done

.Lstep4_dot:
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
    
    /* The result is in the lower 64 bits of xmm5. */
    
    /* w[i] += alpha * dot */
    vmulsd    %xmm0, %xmm5, %xmm5    /* alpha * dot */
    vmovsd    (%r12,%rax,8), %xmm3   /* w[i] */
    vaddsd    %xmm5, %xmm3, %xmm3    /* w[i] + alpha*dot */
    vmovsd    %xmm3, (%r12,%rax,8)   /* Store */

    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Lstep4_outer

.Lstep4_done:
    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size  gemver, .-gemver
