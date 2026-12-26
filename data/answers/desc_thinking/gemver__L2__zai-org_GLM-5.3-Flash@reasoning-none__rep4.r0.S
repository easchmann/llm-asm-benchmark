/* call-id: 726678 */
/*
 * gemver - x86-64, GNU assembler (AT&T syntax), System V ABI.
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * A is n x n, row-major: A(i,j) = A[i*n+j].  Computed in order:
 *   1) A(i,j) += u1(i)*v1(j) + u2(i)*v2(j)
 *   2) x(i)   += beta * A(j,i) * y(j)            (uses updated A)
 *   3) x(i)   += z(i)
 *   4) w(i)   += alpha * sum_j A(i,j) * x(j)     (uses updated A and x)
 *
 * Arguments: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, u1=%rdx, v1=%rcx,
 *            u2=%r8, v2=%r9, and w,x,y,z on the stack.
 * Only AVX (VEX, 128/256-bit) and SSE2-class scalar ops are used.
 */

    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    endbr64
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx              /* %rbx = A */
    movq    %rdi, %rsi              /* %rsi = n */
    movq    %rdi, %r10
    shlq    $3, %r10                /* %r10 = row stride in bytes (8n) */
    movq    %rsi, %r11
    andq    $-4, %r11
    shlq    $3, %r11                /* %r11 = bytes covered by 4-wide chunks */
    movq    56(%rsp), %rbp          /* w  (stack args are 8 places higher */
    movq    64(%rsp), %r12          /* x   after the six pushes)          */
    movq    72(%rsp), %r13          /* y */
    movq    80(%rsp), %r14          /* z */
    subq    $16, %rsp
    vmovsd  %xmm0, 8(%rsp)          /* alpha slot */
    vmovsd  %xmm1, (%rsp)           /* beta slot  */

/* ---------------- step 1: A(i,j) += u1(i)*v1(j) + u2(i)*v2(j) ------- */
    movq    %rbx, %r15              /* current row of A */
    xorl    %edi, %edi              /* i = 0 */
    .p2align 4
.L1_row:
    vbroadcastsd (%rdx,%rdi,8), %ymm0   /* u1(i) */
    vbroadcastsd (%r8,%rdi,8),  %ymm1   /* u2(i) */
    xorl    %eax, %eax                  /* byte offset j */
    .p2align 4
.L1_vec:
    vmovupd (%rcx,%rax), %ymm2          /* v1[j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2         /* u1(i)*v1   */
    vmovupd (%r9,%rax),  %ymm3          /* v2[j..j+3] */
    vmulpd  %ymm1, %ymm3, %ymm3         /* u2(i)*v2   */
    vmovupd (%r15,%rax), %ymm4          /* A          */
    vaddpd  %ymm2, %ymm4, %ymm4         /* A + u1v1   */
    vaddpd  %ymm3, %ymm4, %ymm4         /*   + u2v2   */
    vmovupd %ymm4, (%r15,%rax)
    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .L1_vec
    .p2align 4
.L1_tail:
    vmovsd  (%rcx,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2         /* u1(i)*v1(j) */
    vmovsd  (%r9,%rax),  %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3         /* u2(i)*v2(j) */
    vaddsd  (%r15,%rax), %xmm2, %xmm2   /* A + u1v1    */
    vaddsd  %xmm3, %xmm2, %xmm2         /*   + u2v2    */
    vmovsd  %xmm2, (%r15,%rax)
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .L1_tail
.L1_next:
    addq    %r10, %r15
    incq    %rdi
    cmpq    %rsi, %rdi
    jb      .L1_row

/* ---------------- step 2: x(i) += beta*A(j,i)*y(j), sweep rows j ---- */
    movq    %rbx, %r15
    xorl    %edi, %edi                  /* j = 0 */
    vbroadcastsd (%rsp), %ymm9           /* beta */
    .p2align 4
.L2_row:
    vbroadcastsd (%r13,%rdi,8), %ymm0    /* y(j) */
    xorl    %eax, %eax                   /* byte offset i */
    .p2align 4
.L2_vec:
    vmovupd (%r15,%rax), %ymm2           /* A(j,i..i+3) */
    vmulpd  %ymm9, %ymm2, %ymm2          /* beta*A      */
    vmulpd  %ymm0, %ymm2, %ymm2          /*      * y(j) */
    vaddpd  (%r12,%rax), %ymm2, %ymm2    /*   + x(i..)  */
    vmovupd %ymm2, (%r12,%rax)
    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .L2_vec
    .p2align 4
.L2_tail:
    vmovsd  (%r15,%rax), %xmm2
    vmulsd  (%rsp), %xmm2, %xmm2
    vmulsd  %xmm0,  %xmm2, %xmm2
    vaddsd  (%r12,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rax)
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .L2_tail
.L2_next:
    addq    %r10, %r15
    incq    %rdi
    cmpq    %rsi, %rdi
    jb      .L2_row

/* ---------------- step 2b: x(i) += z(i) ---------------------------- */
    xorl    %eax, %eax
    .p2align 4
.L2z_vec:
    vmovupd (%r12,%rax), %ymm2
    vaddpd  (%r14,%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rax)
    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .L2z_vec
    .p2align 4
.L2z_tail:
    vmovsd  (%r12,%rax), %xmm2
    vaddsd  (%r14,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rax)
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .L2z_tail

/* ---------------- step 3: w(i) += alpha * dot(A row i, x) ---------- */
    movq    %rbx, %r15
    xorl    %edi, %edi                   /* i = 0 */
    vbroadcastsd 8(%rsp), %ymm0           /* alpha */
    .p2align 4
.L3_row:
    vxorpd  %ymm3, %ymm3, %ymm3           /* four lane partial sums */
    vxorpd  %xmm5, %xmm5, %xmm5           /* scalar tail partial    */
    xorl    %eax, %eax                    /* byte offset j */
    .p2align 4
.L3_vec:
    vmovupd (%r15,%rax), %ymm2            /* A(i,j..j+3) */
    vmulpd  %ymm0, %ymm2, %ymm2           /* alpha*A     */
    vmulpd  (%r12,%rax), %ymm2, %ymm2     /*       * x   */
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .L3_vec
    .p2align 4
.L3_tail:
    vmovsd  (%r15,%rax), %xmm2
    vmulsd  8(%rsp), %xmm2, %xmm2
    vmulsd  (%r12,%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .L3_tail
    vextractf128 $1, %ymm3, %xmm2         /* lanes 2,3 */
    vaddpd  %xmm3, %xmm2, %xmm2           /* {l0+l2, l1+l3} */
    vhaddpd %xmm2, %xmm2, %xmm2           /* full sum       */
    vaddsd  %xmm5, %xmm2, %xmm2           /* + tail sum     */
    vaddsd  (%rbp,%rdi,8), %xmm2, %xmm2   /* + w(i)         */
    vmovsd  %xmm2, (%rbp,%rdi,8)
.L3_next:
    addq    %r10, %r15
    incq    %rdi
    cmpq    %rsi, %rdi
    jb      .L3_row

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
