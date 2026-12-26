/* gemver: x86-64 System V AMD64 ABI, GNU assembler, AT&T syntax.

   void gemver(long n, double alpha, double beta, double *A,
               const double *u1, const double *v1,
               const double *u2, const double *v2,
               double *w, double *x, const double *y, const double *z);

   Entry state: rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2,
   r9 = v2, xmm0 = alpha, xmm1 = beta. The stack holds
   8(rsp) = w, 16(rsp) = x, 24(rsp) = y, 32(rsp) = z.

   Six callee saved registers are pushed, so the stack arguments
   become 56(rsp) = w, 64(rsp) = x, 72(rsp) = y, 80(rsp) = z.
   rsp is never touched again.

   Every accumulator receives its terms in strictly increasing j order
   and only separate multiply and add instructions are used (no fused
   multiply add, no reassociation), so the results are bit identical to
   the scalar C source. Nothing is ever read or written outside the
   bounds of the arrays. */

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15              /* r15 = n                          */
    movq    %rsi, %r14              /* r14 = base of A                  */
    leaq    0(,%r15,8), %rax        /* rax = 8n, stride of one A row    */
    movq    %r15, %r11
    shrq    $2, %r11                /* r11 = q = n right shifted by 2   */
    movq    %r15, %r10
    andq    $3, %r10                /* r10 = r = n and 3                */

    /* ---- Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j] ---- */

    movq    %rdx, %r12              /* r12 = u1                         */
    movq    %r8,  %r13              /* r13 = u2                         */
    movq    %r14, %rbx              /* rbx = A row base                 */
    movq    %r15, %rbp              /* rbp = rows left                  */

.Lph1row:
    vbroadcastsd (%r12), %ymm2      /* ymm2 holds u1[i] in all lanes    */
    vbroadcastsd (%r13), %ymm3      /* ymm3 holds u2[i] in all lanes    */

    testq   %r11, %r11
    jz      .Lph1tail
    xorq    %rdi, %rdi
    movq    %r11, %rsi
.Lph1vec:
    vmovupd (%rbx,%rdi), %ymm4      /* four values of A[i][j]           */
    vmovupd (%rcx,%rdi), %ymm5      /* four values of v1[j]             */
    vmulpd  %ymm2, %ymm5, %ymm5     /* u1[i] times v1                   */
    vaddpd  %ymm4, %ymm5, %ymm4     /* A plus u1 times v1               */
    vmovupd (%r9,%rdi), %ymm6       /* four values of v2[j]             */
    vmulpd  %ymm3, %ymm6, %ymm6     /* u2[i] times v2                   */
    vaddpd  %ymm4, %ymm6, %ymm4     /* add u2 times v2                  */
    vmovupd %ymm4, (%rbx,%rdi)
    addq    $32, %rdi
    decq    %rsi
    jnz     .Lph1vec

.Lph1tail:
    testq   %r10, %r10
    jz      .Lph1next
    vmovsd  (%r12), %xmm2           /* scalar u1[i]                     */
    vmovsd  (%r13), %xmm3           /* scalar u2[i]                     */
    movq    %r11, %rdi
    shlq    $5, %rdi                /* offset of element 4q             */
    movq    %r10, %rsi
.Lph1sca:
    vmovsd  (%rbx,%rdi), %xmm4
    vmovsd  (%rcx,%rdi), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vmovsd  (%r9,%rdi), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vmovsd  %xmm4, (%rbx,%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .Lph1sca

.Lph1next:
    addq    %rax, %rbx              /* next row of A                    */
    addq    $8, %r12                /* next element of u1               */
    addq    $8, %r13                /* next element of u2               */
    decq    %rbp
    jnz     .Lph1row

    /* ---- Phase 2: x[i] = x[i] + beta * A[j*n+i] * y[j] -----------
       The loops are exchanged: j outer, i inner. Each x[i] still
       accumulates its terms in ascending j order, while the inner
       dimension becomes contiguous in memory. ---------------------- */

    vbroadcastsd %xmm1, %ymm2       /* ymm2 holds beta in all lanes     */
    movq    72(%rsp), %r12          /* r12 = y                          */
    movq    64(%rsp), %r13          /* r13 = x                          */
    movq    %r14, %rbx              /* rbx = A row base of row j        */
    movq    %r15, %rbp              /* rbp = columns left (j loops)     */

.Lph2row:
    vbroadcastsd (%r12), %ymm3      /* ymm3 holds y[j] in all lanes     */

    testq   %r11, %r11
    jz      .Lph2tail
    xorq    %rdi, %rdi
    movq    %r11, %rsi
.Lph2vec:
    vmovupd (%rbx,%rdi), %ymm4      /* A[j][i] block                    */
    vmulpd  %ymm2, %ymm4, %ymm4     /* beta times A                     */
    vmulpd  %ymm3, %ymm4, %ymm4     /* times y[j]                       */
    vaddpd  (%r13,%rdi), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rdi)
    addq    $32, %rdi
    decq    %rsi
    jnz     .Lph2vec

.Lph2tail:
    testq   %r10, %r10
    jz      .Lph2next
    movq    %r11, %rdi
    shlq    $5, %rdi
    movq    %r10, %rsi
.Lph2sca:
    vmovsd  (%rbx,%rdi), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     /* beta times A                     */
    vmulsd  %xmm3, %xmm4, %xmm4     /* times y[j]                       */
    vaddsd  (%r13,%rdi), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .Lph2sca

.Lph2next:
    addq    %rax, %rbx              /* next row of A                    */
    addq    $8, %r12                /* next element of y                */
    decq    %rbp
    jnz     .Lph2row

    /* ---- Phase 3: x[i] = x[i] + z[i] ---------------------------- */

    movq    64(%rsp), %r12          /* r12 = x                          */
    movq    80(%rsp), %r13          /* r13 = z                          */

    testq   %r11, %r11
    jz      .Lph3tail
    xorq    %rdi, %rdi
    movq    %r11, %rsi
.Lph3vec:
    vmovupd (%r12,%rdi), %ymm2
    vaddpd  (%r13,%rdi), %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdi)
    addq    $32, %rdi
    decq    %rsi
    jnz     .Lph3vec

.Lph3tail:
    testq   %r10, %r10
    jz      .Lph4
    movq    %r11, %rdi
    shlq    $5, %rdi
    movq    %r10, %rsi
.Lph3sca:
    vmovsd  (%r13,%rdi), %xmm2
    vaddsd  (%r12,%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .Lph3sca

    /* ---- Phase 4: w[i] = w[i] + alpha * A[i*n+j] * x[j] ---------
       The j chain of every w[i] must stay in ascending order, so the
       vectorisation runs across four rows at a time while j remains a
       sequential chain. The remaining rows use a scalar chain. ----- */

.Lph4:
    vbroadcastsd %xmm0, %ymm2       /* ymm2 holds alpha in all lanes    */
    movq    64(%rsp), %r12          /* r12 = x                          */
    movq    56(%rsp), %rbp          /* rbp = w                          */
    movq    %r14, %rbx              /* rbx = A row base                 */
    movq    %r11, %rsi              /* rsi = blocks of four rows        */
    testq   %rsi, %rsi
    jz      .Lph4tail

.Lph4blk:
    leaq    (%rbx,%rax), %rcx       /* row i0 plus 1                    */
    leaq    (%rcx,%rax), %rdx       /* row i0 plus 2                    */
    leaq    (%rdx,%rax), %r8        /* row i0 plus 3                    */

    vmovupd (%rbp), %ymm4           /* w[i0] through w[i0+3]            */
    xorq    %rdi, %rdi
    movq    %r15, %r9               /* j counter                        */
.Lph4j:
    vmovsd  (%rbx,%rdi), %xmm5      /* A[i0  ][j]                       */
    vmovsd  (%rcx,%rdi), %xmm6      /* A[i0+1][j]                       */
    vmovsd  (%rdx,%rdi), %xmm7      /* A[i0+2][j]                       */
    vmovsd  (%r8,%rdi), %xmm8       /* A[i0+3][j]                       */
    vunpcklpd %ymm6, %ymm5, %ymm5   /* first two values                 */
    vunpcklpd %ymm8, %ymm7, %ymm7   /* last two values                  */
    vinsertf128 $1, %xmm7, %ymm5, %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5     /* alpha times A                    */
    vbroadcastsd (%r12,%rdi), %ymm6 /* x[j] in all lanes                */
    vmulpd  %ymm6, %ymm5, %ymm5     /* times x[j]                       */
    vaddpd  %ymm4, %ymm5, %ymm4
    addq    $8, %rdi
    decq    %r9
    jnz     .Lph4j

    vmovupd %ymm4, (%rbp)
    leaq    (%rbx,%rax,4), %rbx     /* next block of rows               */
    addq    $32, %rbp               /* next block of w                  */
    decq    %rsi
    jnz     .Lph4blk

.Lph4tail:
    testq   %r10, %r10
    jz      .Ldone

.Lph4trow:
    vmovsd  (%rbp), %xmm4           /* running sum of w[i]              */
    xorq    %rdi, %rdi
    movq    %r15, %r9
.Lph4tj:
    vmovsd  (%rbx,%rdi), %xmm5      /* A[i][j]                          */
    vmulsd  %xmm0, %xmm5, %xmm5     /* alpha times A                    */
    vmulsd  (%r12,%rdi), %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    addq    $8, %rdi
    decq    %r9
    jnz     .Lph4tj

    vmovsd  %xmm4, (%rbp)
    addq    %rax, %rbx              /* next row of A                    */
    addq    $8, %rbp                /* next element of w                */
    decq    %r10
    jnz     .Lph4trow

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
