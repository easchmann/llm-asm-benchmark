        .text
        .globl  gemver
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save parameters */
        movq    %rdi, %r12          /* n */
        movsd   %xmm0, .alpha(%rip) /* alpha */
        movsd   %xmm1, .beta(%rip)  /* beta */
        movq    %rdx, .A(%rip)      /* A */
        movq    %rcx, .u1(%rip)     /* u1 */
        movq    %r8,  .v1(%rip)     /* v1 */
        movq    %r9,  .u2(%rip)     /* u2 */
        movq    16(%rbp), %rax      /* v2 */
        movq    %rax, .v2(%rip)
        movq    24(%rbp), %rax      /* w */
        movq    %rax, .w(%rip)
        movq    32(%rbp), %rax      /* x */
        movq    %rax, .x(%rip)
        movq    40(%rbp), %rax      /* y */
        movq    %rax, .y(%rip)
        movq    48(%rbp), %rax      /* z */
        movq    %rax, .z(%rip)

        /* ----------------------------------------------------------------
           Step 1: A = A + u1*v1^T + u2*v2^T
           ---------------------------------------------------------------- */
        testq   %r12, %r12
        jle     .Lstep2

        movq    .A(%rip), %rax
        movq    .u1(%rip), %rsi
        movq    .v1(%rip), %rdx
        movq    .u2(%rip), %rcx
        movq    .v2(%rip), %r8

        xorq    %r9, %r9            /* i */
.Ls1_i:
        cmpq    %r12, %r9
        jge     .Lstep2

        /* Load u1[i], u2[i] */
        vmovsd  (%rsi,%r9,8), %xmm0
        vmovsd  (%rcx,%r9,8), %xmm1
        vbroadcastsd %xmm0, %ymm0   /* u1[i] in all 4 lanes */
        vbroadcastsd %xmm1, %ymm1   /* u2[i] in all 4 lanes */

        /* A row pointer */
        movq    %r9, %rdi
        imulq   %r12, %rdi
        leaq    (%rax,%rdi,8), %r10 /* &A[i][0] */

        /* j loop, 4 elements at a time */
        xorq    %r11, %r11           /* j */
        movq    %r12, %rdi
        shrq    $2, %rdi            /* n/4 */
        testq   %rdi, %rdi
        jz      .Ls1_scal

        movq    %rdi, %r13
.Ls1_vec:
        vmovupd (%r10,%r11,8), %ymm2         /* A[i][j..j+3] */
        vmovupd (%rdx,%r11,8), %ymm3         /* v1[j..j+3] */
        vmovupd (%r8,%r11,8), %ymm4          /* v2[j..j+3] */
        vmulpd  %ymm0, %ymm3, %ymm3          /* u1[i]*v1[j..] */
        vmulpd  %ymm1, %ymm4, %ymm4          /* u2[i]*v2[j..] */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd %ymm2, (%r10,%r11,8)
        addq    $4, %r11
        decq    %r13
        jnz     .Ls1_vec

.Ls1_scal:
        cmpq    %r12, %r11
        jge     .Ls1_next
.Ls1_scal_lp:
        vmovsd  (%r10,%r11,8), %xmm2
        vmovsd  (%rdx,%r11,8), %xmm3
        vmovsd  (%r8,%r11,8), %xmm4
        vmulsd  %xmm0, %xmm3, %xmm3
        vmulsd  %xmm1, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r11,8)
        incq    %r11
        cmpq    %r12, %r11
        jl      .Ls1_scal_lp

.Ls1_next:
        incq    %r9
        jmp     .Ls1_i

        /* ----------------------------------------------------------------
           Step 2: x = x + beta * A^T y + z
           x[j] += beta * sum_i A[i][j] * y[i] + z[j]
           ---------------------------------------------------------------- */
.Lstep2:
        testq   %r12, %r12
        jle     .Lstep3

        /* Initialize x[j] = x[j] + z[j] first (finer loop), then accumulate
           beta * A^T y.  Actually we need to compute A^T y first because
           no dependency; we just do: x[j] = (x[j] + z[j]) + beta * sum_i A[i][j]*y[i] */

        /* First pass: x[j] += z[j] with AVX */
        movq    .x(%rip), %rsi
        movq    .z(%rip), %rdx
        xorq    %rax, %rax
        movq    %r12, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Ls2_prefix_scalar
        movq    %rcx, %rdi
.Ls2_prefix_vec:
        vmovupd (%rsi,%rax,8), %ymm0
        vmovupd (%rdx,%rax,8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rax,8)
        addq    $4, %rax
        decq    %rdi
        jnz     .Ls2_prefix_vec
.Ls2_prefix_scalar:
        cmpq    %r12, %rax
        jge     .Ls2_acc
        movq    %rax, %rdi
.Ls2_prefix_scalar_lp:
        vmovsd  (%rsi,%rdi,8), %xmm0
        vmovsd  (%rdx,%rdi,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rdi,8)
        incq    %rdi
        cmpq    %r12, %rdi
        jl      .Ls2_prefix_scalar_lp

.Ls2_acc:
        /* Now accumulate beta * sum_i A[i][j] * y[i] into x[j].
           For each row i:
             for j=0..n-1: x[j] += beta * A[i][j] * y[i]
           => per row i: broadcast beta*y[i], row vector A[i][j] * factor added to x.
        */
        movq    .A(%rip), %r10
        movq    .y(%rip), %r11
        movsd   .beta(%rip), %xmm10
        movq    .x(%rip), %r13

        xorq    %r9, %r9            /* i */
.Ls2_i:
        cmpq    %r12, %r9
        jge     .Lstep3

        vmovsd  (%r11,%r9,8), %xmm0 /* y[i] */
        vmulsd  %xmm10, %xmm0, %xmm0 /* beta*y[i] */
        vbroadcastsd %xmm0, %ymm0

        /* row pointer */
        movq    %r9, %rax
        imulq   %r12, %rax
        leaq    (%r10,%rax,8), %rsi  /* &A[i][0] */

        xorq    %rdi, %rdi
        movq    %r12, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Ls2_scalar

        movq    %rcx, %r14
.Ls2_vec:
        vmovupd (%rsi,%rdi,8), %ymm1
        vmovupd (%r13,%rdi,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rdi,8)
        addq    $4, %rdi
        decq    %r14
        jnz     .Ls2_vec

.Ls2_scalar:
        cmpq    %r12, %rdi
        jge     .Ls2_next
.Ls2_scalar_lp:
        vmovsd  (%rsi,%rdi,8), %xmm1
        vmovsd  (%r13,%rdi,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rdi,8)
        incq    %rdi
        cmpq    %r12, %rdi
        jl      .Ls2_scalar_lp

.Ls2_next:
        incq    %r9
        jmp     .Ls2_i

        /* ----------------------------------------------------------------
           Step 3: w = w + alpha * A * x
           for each row i: w[i] += alpha * sum_j A[i][j] * x[j]
           ---------------------------------------------------------------- */
.Lstep3:
        testq   %r12, %r12
        jle     .Ldone

        movq    .A(%rip), %r10
        movq    .x(%rip), %r11
        movq    .w(%rip), %r13
        movsd   .alpha(%rip), %xmm10

        xorq    %r9, %r9            /* i */
.Ls3_i:
        cmpq    %r12, %r9
        jge     .Ldone

        /* Broadcast alpha */
        vmovddup %xmm10, %ymm0      /* alpha in all lanes (use as scalars later) */

        /* Compute dot product of row A[i] with x */
        movq    %r9, %rax
        imulq   %r12, %rax
        leaq    (%r10,%rax,8), %rsi  /* &A[i][0] */

        /* vector dot product, 4 at a time */
        vxorpd  %ymm1, %ymm1, %ymm1 /* sum accumulator */
        vxorpd  %xmm2, %xmm2, %xmm2 /* tail sum */

        xorq    %rdi, %rdi
        movq    %r12, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Ls3_scalar

        movq    %rcx, %r14
.Ls3_vec:
        vmovupd (%rsi,%rdi,8), %ymm3
        vmovupd (%r11,%rdi,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %rdi
        decq    %r14
        jnz     .Ls3_vec

        /* Reduce ymm1 to scalar */
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpcklpd %xmm1, %xmm1, %xmm3
        vunpckhpd %xmm1, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm2

.Ls3_scalar:
        cmpq    %r12, %rdi
        jge     .Ls3_finish
.Ls3_scalar_lp:
        vmovsd  (%rsi,%rdi,8), %xmm3
        vmulsd  (%r11,%rdi,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %rdi
        cmpq    %r12, %rdi
        jl      .Ls3_scalar_lp

.Ls3_finish:
        /* w[i] += alpha * sum */
        vmulsd  %xmm10, %xmm2, %xmm2
        vmovsd  (%r13,%r9,8), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r13,%r9,8)

        incq    %r9
        jmp     .Ls3_i

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        retq

        .bss
        .align 8
.alpha: .zero   8
.beta:  .zero   8
.A:     .zero   8
.u1:    .zero   8
.v1:    .zero   8
.u2:    .zero   8
.v2:    .zero   8
.w:     .zero   8
.x:     .zero   8
.y:     .zero   8
.z:     .zero   8
