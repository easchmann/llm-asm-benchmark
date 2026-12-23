/* gemver - x86-64, GNU assembler, AT&T syntax, System V ABI
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Register map after prologue:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   xmm0 = alpha, xmm1 = beta
 *   r10 = w, r11 = x, rbx = y, r12 = z
 *   r13 = current row pointer of A, r14 = row index, rax = column index
 *   r15 = n & -4 (limit of the 4-wide vector part)
 */
    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* stack args (return address + 5 pushes = 48 bytes) */
    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* vector limit */

    /*---------------------------------------------------------------
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     *-------------------------------------------------------------*/
    movq    %rsi, %r13
    xorq    %r14, %r14              /* i = 0 */
.L1row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] in all lanes */
    vbroadcastsd (%r8,%r14,8),  %ymm3   /* u2[i] in all lanes */
    xorq    %rax, %rax              /* j = 0 */
.L1vec:
    cmpq    %r15, %rax
    jae     .L1tail
    vmovupd (%r13,%rax,8), %ymm4    /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm5    /* v1 */
    vmulpd  %ymm5, %ymm2, %ymm6     /* u1[i]*v1[j] */
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd (%r9,%rax,8),  %ymm5    /* v2 */
    vmulpd  %ymm5, %ymm3, %ymm6     /* u2[i]*v2[j] */
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1vec
.L1tail:
    cmpq    %rdi, %rax
    jae     .L1next
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm6     /* low lane of xmm2 is u1[i] */
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8),  %xmm5
    vmulsd  %xmm5, %xmm3, %xmm6     /* low lane of xmm3 is u2[i] */
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .L1tail
.L1next:
    leaq    (%r13,%rdi,8), %r13     /* next row of A */
    incq    %r14
    cmpq    %rdi, %r14
    jb      .L1row

    /*---------------------------------------------------------------
     * Step 2: x[c] += beta * A[r][c] * y[r]   (row by row)
     *-------------------------------------------------------------*/
    movq    %rsi, %r13
    xorq    %r14, %r14              /* r = 0 */
.L2row:
    vmovsd  (%rbx,%r14,8), %xmm2    /* y[r] */
    vmulsd  %xmm1, %xmm2, %xmm2     /* t = beta * y[r] */
    vbroadcastsd %xmm2, %ymm2       /* t in all lanes */
    xorq    %rax, %rax              /* c = 0 */
.L2vec:
    cmpq    %r15, %rax
    jae     .L2tail
    vmovupd (%r11,%rax,8), %ymm4    /* x[c..c+3] */
    vmovupd (%r13,%rax,8), %ymm5    /* A[r][c..c+3] */
    vmulpd  %ymm5, %ymm2, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L2vec
.L2tail:
    cmpq    %rdi, %rax
    jae     .L2next
    vmovsd  (%r11,%rax,8), %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    jmp     .L2tail
.L2next:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .L2row

    /*---------------------------------------------------------------
     * Step 3: x[c] += z[c]
     *-------------------------------------------------------------*/
    xorq    %rax, %rax
.L3vec:
    cmpq    %r15, %rax
    jae     .L3tail
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L3vec
.L3tail:
    cmpq    %rdi, %rax
    jae     .L4init
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    jmp     .L3tail

    /*---------------------------------------------------------------
     * Step 4: w[i] += alpha * (sum over j of A[i][j] * x[j])
     *-------------------------------------------------------------*/
.L4init:
    movq    %rsi, %r13
    xorq    %r14, %r14              /* i = 0 */
.L4row:
    vxorpd  %ymm3, %ymm3, %ymm3     /* 4-lane accumulator */
    xorq    %rax, %rax              /* j = 0 */
.L4vec:
    cmpq    %r15, %rax
    jae     .L4red
    vmovupd (%r13,%rax,8), %ymm4    /* A[i][j..j+3] */
    vmulpd  (%r11,%rax,8), %ymm4, %ymm4 /* * x[j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rax
    jmp     .L4vec
.L4red:
    /* horizontal sum of ymm3 into low lane of xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
.L4tail:
    cmpq    %rdi, %rax
    jae     .L4store
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r11,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rax
    jmp     .L4tail
.L4store:
    vmulsd  %xmm0, %xmm3, %xmm3     /* alpha * dot */
    vmovsd  (%r10,%r14,8), %xmm4    /* w[i] */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13     /* next row of A */
    incq    %r14
    cmpq    %rdi, %r14
    jb      .L4row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
