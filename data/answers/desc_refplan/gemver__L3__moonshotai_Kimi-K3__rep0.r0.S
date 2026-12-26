    .text
    .globl  gemver
    .type   gemver, @function

/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V ABI:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta
 *   rsi = A,  rdx  = u1,     rcx  = v1,  r8 = u2,  r9 = v2
 *   on entry (above return address): w @ 8(%rsp), x @ 16(%rsp),
 *                                    y @ 24(%rsp), z @ 32(%rsp)
 *
 * After the 5 pushes below: w @ 48(%rsp), x @ 56(%rsp),
 *                           y @ 64(%rsp), z @ 72(%rsp).
 *
 * Register map (callee-saved regs are pushed):
 *   r10 = w,  r11 = x,  rbx = y,  r12 = z
 *   r13 = pointer to current row of A (advances by 8*n)
 *   r14 = row index,  rax = column index,  r15 = n & -4
 *   xmm0 = alpha (kept), xmm1 = beta (kept), ymm2..ymm7 = temporaries
 */
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10          /* r10 = w */
    movq    56(%rsp), %r11          /* r11 = x */
    movq    64(%rsp), %rbx          /* rbx = y */
    movq    72(%rsp), %r12          /* r12 = z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* r15 = n & ~3 (multiple-of-4 bound) */

    /* ------------------------------------------------------------
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ------------------------------------------------------------ */
    movq    %rsi, %r13              /* r13 = &A[0][0] */
    xorq    %r14, %r14              /* i = 0 */
.Lrow1:
    cmpq    %rdi, %r14
    jge     .Ldone1

    vbroadcastsd (%rdx,%r14,8), %ymm2       /* u1[i] in all lanes */
    vbroadcastsd (%r8,%r14,8),  %ymm3       /* u2[i] in all lanes */

    xorq    %rax, %rax              /* j = 0 */
.Lvec1:
    cmpq    %r15, %rax
    jge     .Ltail1
    vmovupd (%r13,%rax,8), %ymm4    /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm5    /* v1[j..j+3] */
    vmulpd  %ymm5, %ymm2, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4     /* += u1[i]*v1[j] */
    vmovupd (%r9,%rax,8),  %ymm5    /* v2[j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4     /* += u2[i]*v2[j] */
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvec1
.Ltail1:
    cmpq    %rdi, %rax
    jge     .Lrowend1
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm5     /* xmm2 low = u1[i] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r9,%rax,8),  %xmm3, %xmm5     /* xmm3 low = u2[i] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Ltail1
.Lrowend1:
    leaq    (%r13,%rdi,8), %r13     /* advance one row of A */
    addq    $1, %r14
    jmp     .Lrow1
.Ldone1:

    /* ------------------------------------------------------------
     * Step 2: x[c] += beta * y[r] * A[r][c]   (uses updated A)
     * ------------------------------------------------------------ */
    vbroadcastsd %xmm1, %ymm7               /* beta in all lanes */

    movq    %rsi, %r13
    xorq    %r14, %r14
.Lrow2:
    cmpq    %rdi, %r14
    jge     .Ldone2

    vbroadcastsd (%rbx,%r14,8), %ymm2       /* y[r] in all lanes */
    vmulpd  %ymm7, %ymm2, %ymm2             /* t = beta*y[r] */

    xorq    %rax, %rax              /* c = 0 */
.Lvec2:
    cmpq    %r15, %rax
    jge     .Ltail2
    vmovupd (%r13,%rax,8), %ymm4    /* A[r][c..c+3] */
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  (%r11,%rax,8), %ymm5, %ymm5     /* + x[c..c+3] */
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lvec2
.Ltail2:
    cmpq    %rdi, %rax
    jge     .Lrowend2
    vmulsd  (%r13,%rax,8), %xmm2, %xmm4     /* xmm2 low = beta*y[r] */
    vaddsd  (%r11,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ltail2
.Lrowend2:
    leaq    (%r13,%rdi,8), %r13
    addq    $1, %r14
    jmp     .Lrow2
.Ldone2:

    /* ------------------------------------------------------------
     * Step 3: x[c] += z[c]
     * ------------------------------------------------------------ */
    xorq    %rax, %rax              /* c = 0 */
.Lvec3:
    cmpq    %r15, %rax
    jge     .Ltail3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lvec3
.Ltail3:
    cmpq    %rdi, %rax
    jge     .Ldone3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Ltail3
.Ldone3:

    /* ------------------------------------------------------------
     * Step 4: w[i] += alpha * (dot(A[i][:], x))   (uses updated x)
     * ------------------------------------------------------------ */
    movq    %rsi, %r13
    xorq    %r14, %r14
.Lrow4:
    cmpq    %rdi, %r14
    jge     .Ldone4

    vxorpd  %ymm2, %ymm2, %ymm2             /* 4-lane accumulator = 0 */
    xorq    %rax, %rax              /* j = 0 */
.Lvec4:
    cmpq    %r15, %rax
    jge     .Lred4
    vmovupd (%r13,%rax,8), %ymm4    /* A[i][j..j+3] */
    vmulpd  (%r11,%rax,8), %ymm4, %ymm5     /* * x[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lvec4
.Lred4:
    /* horizontal sum of ymm2 into xmm2 (low lane) */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Ltail4:
    cmpq    %rdi, %rax
    jge     .Lstore4
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r11,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    addq    $1, %rax
    jmp     .Ltail4
.Lstore4:
    vmulsd  %xmm0, %xmm2, %xmm2             /* alpha * dot */
    vaddsd  (%r10,%r14,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13
    addq    $1, %r14
    jmp     .Lrow4
.Ldone4:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
