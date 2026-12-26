/* call-id: 052580 */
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
 *   2) x(i)   += beta * A(j,i) * y(j)        (sweep over rows j, uses new A)
 *   3) x(i)   += z(i)
 *   4) w(i)   += alpha * sum_j A(i,j)*x(j)   (uses new A and new x)
 *
 * Arguments: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, u1=%rdx, v1=%rcx,
 *            u2=%r8, v2=%r9, and w,x,y,z on the stack.
 *
 * NOTE: every 4-wide vector loop and every scalar tail loop is entered
 * through an explicit pre-test, so no chunk is ever processed beyond
 * element n-1 (a do-while fallthrough would read/write one element
 * past the row/vector end when n % 4 == 0 or n < 4).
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

    /* Entry stack: [rsp+0]=retaddr, +8=w, +16=x, +24=y, +32=z.
       After 6 pushes (48 bytes): w=56, x=64, y=72, z=80. */
    movq    56(%rsp), %r12          /* w */
    movq    64(%rsp), %r13          /* x */
    movq    72(%rsp), %r14          /* y */
    movq    80(%rsp), %r15          /* z */

    movq    %rsi, %rbx              /* %rbx = A */
    movq    %rdi, %rsi              /* %rsi = n */
    movq    %rsi, %r11
    shlq    $3, %r11                /* %r11 = 8n: row / whole-vector byte length */
    movq    %rsi, %r10
    andq    $-4, %r10
    shlq    $3, %r10                /* %r10 = 8*(n & ~3): bytes done in 4-wide chunks */

    subq    $16, %rsp
    vmovsd  %xmm0, 8(%rsp)          /* alpha slot */
    vmovsd  %xmm1, (%rsp)           /* beta slot  */

/* ---------------- step 1: A(i,j) += u1(i)*v1(j) + u2(i)*v2(j) ------- */
    movq    %rbx, %rbp              /* current row of A */
    xorl    %edi, %edi              /* i = 0 */
    .p2align 4
.L1_row:
    vbroadcastsd (%rdx,%rdi,8), %ymm0   /* u1(i) */
    vbroadcastsd (%r8,%rdi,8),  %ymm1   /* u2(i) */
    xorl    %eax, %eax                  /* byte offset j */
    cmpq    %r10, %rax                  /* pre-test: any 4-wide chunk? */
    jae     .L1_tg
    .p2align 4
.L1_vec:
    vmovupd (%rcx,%rax), %ymm2          /* v1[j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2         /* u1(i)*v1   */
    vmovupd (%r9,%rax),  %ymm3          /* v2[j..j+3] */
    vmulpd  %ymm1, %ymm3, %ymm3         /* u2(i)*v2   */
    vmovupd (%rbp,%rax), %ymm4          /* A          */
    vaddpd  %ymm2, %ymm4, %ymm4         /* A + u1v1   */
    vaddpd  %ymm3, %ymm4, %ymm4         /*   + u2v2   */
    vmovupd %ymm4, (%rbp,%rax)
    addq    $32, %rax
    cmpq    %r10, %rax
    jb      .L1_vec
    .p2align 4
.L1_tg:
    cmpq    %r11, %rax                  /* pre-test: any tail element? */
    jae     .L1_next
.L1_tail:
    vmovsd  (%rcx,%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2         /* u1(i)*v1(j) */
    vmovsd  (%r9,%rax),  %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3         /* u2(i)*v2(j) */
    vaddsd  (%rbp,%rax), %xmm2, %xmm2   /* A + u1v1    */
    vaddsd  %xmm3, %xmm2, %xmm2         /*   + u2v2    */
    vmovsd  %xmm2, (%rbp,%rax)
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .L1_tail
.L1_next:
    addq    %r11, %rbp
    incq    %rdi
    cmpq    %rsi, %rdi
    jb      .L1_row

/* ---------------- step 2: x(i) += beta*A(j,i)*y(j), sweep rows j ---- */
    movq    %rbx, %rbp
    xorl    %edi, %edi                  /* j = 0 */
    vbroadcastsd (%rsp), %ymm9           /* beta */
    .p2align 4
.L2_row:
    vbroadcastsd (%r14,%rdi,8), %ymm0    /* y(j) */
    xorl    %eax, %eax                   /* byte offset i */
    cmpq    %r10, %rax
    jae     .L2_tg
    .p2align 4
.L2_vec:
    vmovupd (%rbp,%rax), %ymm2           /* A(j,i..i+3) */
    vmulpd  %ymm9, %ymm2, %ymm2          /* beta*A      */
    vmulpd  %ymm0, %ymm2, %ymm2          /*      * y(j) */
    vaddpd  (%r13,%rax), %ymm2, %ymm2    /*   + x(i..)  */
    vmovupd %ymm2, (%r13,%rax)
    addq    $32, %rax
    cmpq    %r10, %rax
    jb      .L2_vec
    .p2align 4
.L2_tg:
    cmpq    %r11, %rax
    jae     .L2_next
.L2_tail:
    vmovsd  (%rbp,%rax), %xmm2
    vmulsd  (%rsp), %xmm2, %xmm2         /* beta*A */
    vmulsd  %xmm0,  %xmm2, %xmm2         /*      * y(j) */
    vaddsd  (%r13,%rax), %xmm2, %xmm2    /*   + x(i)    */
    vmovsd  %xmm2, (%r13,%rax)
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .L2_tail
.L2_next:
    addq    %r11, %rbp
    incq    %rdi
    cmpq    %rsi, %rdi
    jb      .L2_row

/* ---------------- step 2b: x(i) += z(i) ---------------------------- */
    xorl    %eax, %eax
    cmpq    %r10, %rax
    jae     .L2z_tg
    .p2align 4
.L2z_vec:
    vmovupd (%r13,%rax), %ymm2
    vaddpd  (%r15,%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax)
    addq    $32, %rax
    cmpq    %r10, %rax
    jb      .L2z_vec
    .p2align 4
.L2z_tg:
    cmpq    %r11, %rax
    jae     .L3_prep
.L2z_tail:
    vmovsd  (%r13,%rax), %xmm2
    vaddsd  (%r15,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax)
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .L2z_tail

/* ---------------- step 3: w(i) += alpha * dot(A row i, x) ---------- */
.L3_prep:
    movq    %rbx, %rbp
    xorl    %edi, %edi                   /* i = 0 */
    vbroadcastsd 8(%rsp), %ymm0           /* alpha */
    .p2align 4
.L3_row:
    vxorpd  %ymm3, %ymm3, %ymm3           /* four lane partial sums */
    vxorpd  %xmm5, %xmm5, %xmm5           /* scalar tail partial    */
    xorl    %eax, %eax                    /* byte offset j */
    cmpq    %r10, %rax
    jae     .L3_fin
    .p2align 4
.L3_vec:
    vmovupd (%rbp,%rax), %ymm2            /* A(i,j..j+3) */
    vmulpd  %ymm0, %ymm2, %ymm2           /* alpha*A     */
    vmulpd  (%r13,%rax), %ymm2, %ymm2     /*       * x   */
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $32, %rax
    cmpq    %r10, %rax
    jb      .L3_vec
    .p2align 4
.L3_fin:
    cmpq    %r11, %rax
    jae     .L3_red
.L3_tail:
    vmovsd  (%rbp,%rax), %xmm2
    vmulsd  8(%rsp), %xmm2, %xmm2         /* alpha*A  */
    vmulsd  (%r13,%rax), %xmm2, %xmm2     /*       * x */
    vaddsd  %xmm2, %xmm5, %xmm5
    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .L3_tail
.L3_red:
    vextractf128 $1, %ymm3, %xmm2         /* lanes 2,3 */
    vaddpd  %xmm3, %xmm2, %xmm2           /* {l0+l2, l1+l3} */
    vunpckhpd %xmm2, %xmm2, %xmm6         /* {l1+l3, l1+l3} */
    vaddsd  %xmm6, %xmm2, %xmm2           /* full sum       */
    vaddsd  %xmm5, %xmm2, %xmm2           /* + tail sum     */
    vaddsd  (%r12,%rdi,8), %xmm2, %xmm2   /* + w(i)         */
    vmovsd  %xmm2, (%r12,%rdi,8)
.L3_next:
    addq    %r11, %rbp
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
