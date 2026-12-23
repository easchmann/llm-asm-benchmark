/*
 * gemver — x86-64 (System V ABI, GNU/AT&T syntax), AVX2.
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * The vector code preserves the exact per-element floating-point
 * operation order of the scalar reference ((A + u1*v1) + u2*v2,
 * ((beta*A)*y, ((alpha*A)*x), so results match the naive C version
 * bit-for-bit. 4 doubles per vector block, scalar tail for n % 4.
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register map */
        movq    %rdi, %rbp              /* rbp = n                        */
        movq    %rsi, %rbx              /* rbx = A                        */
        movq    56(%rsp), %r13          /* r13 = w   (9th arg, stack)     */
        movq    64(%rsp), %r12          /* r12 = x   (10th arg)           */
        movq    72(%rsp), %r14          /* r14 = y   (11th arg)           */
        movq    80(%rsp), %r15          /* r15 = z   (12th arg)           */
        /* rdx = u1, rcx = v1, r8 = u2, r9 = v2 (already loaded) */

        /* broadcast alpha/beta once; kept live through phases 2 and 4 */
        vbroadcastsd %xmm0, %ymm9       /* ymm9 = alpha */
        vbroadcastsd %xmm1, %ymm8       /* ymm8 = beta  */

/* ================= phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===== */
        movq    %rbx, %rax              /* rax = current row of A         */
        xorl    %edi, %edi              /* rdi = i                        */
.Lp1_row:
        vbroadcastsd (%rdx,%rdi,8), %ymm12       /* u1[i] */
        vbroadcastsd (%r8,%rdi,8), %ymm13        /* u2[i] */
        xorl    %esi, %esi              /* rsi = j                        */
        movq    %rbp, %r11
        andq    $-4, %r11               /* vector count (multiple of 4)   */
.Lp1_vec:
        cmpq    %r11, %rsi
        jae     .Lp1_tail
        vmulpd  (%rcx,%rsi,8), %ymm12, %ymm2   /* u1[i]*v1[j..j+3] */
        vmulpd  (%r9,%rsi,8), %ymm13, %ymm3    /* u2[i]*v2[j..j+3] */
        vaddpd  (%rax,%rsi,8), %ymm2, %ymm2    /* A + t1           */
        vaddpd  %ymm3, %ymm2, %ymm2            /* + t2             */
        vmovupd %ymm2, (%rax,%rsi,8)
        addq    $4, %rsi
        jmp     .Lp1_vec
.Lp1_tail:
        movq    %rbp, %r11
        andq    $3, %r11
        jz      .Lp1_next
.Lp1_tl:
        vmovsd  (%rcx,%rsi,8), %xmm4
        vmulsd  %xmm12, %xmm4, %xmm4    /* u1[i]*v1[j] */
        vmovsd  (%r9,%rsi,8), %xmm5
        vmulsd  %xmm13, %xmm5, %xmm5    /* u2[i]*v2[j] */
        vmovsd  (%rax,%rsi,8), %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6     /* A + t1 */
        vaddsd  %xmm5, %xmm6, %xmm6     /* + t2   */
        vmovsd  %xmm6, (%rax,%rsi,8)
        incq    %rsi
        decq    %r11
        jnz     .Lp1_tl
.Lp1_next:
        movq    %rbp, %r11
        shlq    $3, %r11
        addq    %r11, %rax              /* advance to next row */
        incq    %rdi
        cmpq    %rbp, %rdi
        jb      .Lp1_row

/* ================= phase 2: x[i] += beta*A[j][i]*y[j] ================ */
/* Processed row-by-row of A (adding into x), per-element order j=0..   */
        movq    %rbx, %rax              /* rax = row j of A               */
        xorl    %esi, %esi              /* rsi = j                        */
.Lp2_row:
        vmovsd  (%r14,%rsi,8), %xmm3    /* y[j] */
        vbroadcastsd %xmm3, %ymm3
        xorl    %edi, %edi              /* rdi = i (column index)         */
        movq    %rbp, %r11
        andq    $-4, %r11
.Lp2_vec:
        cmpq    %r11, %rdi
        jae     .Lp2_tail
        vmulpd  (%rax,%rdi,8), %ymm8, %ymm0    /* beta*A[j][i..i+3] */
        vmulpd  %ymm3, %ymm0, %ymm0            /* * y[j]            */
        vaddpd  (%r12,%rdi,8), %ymm0, %ymm0    /* x[i..] +=         */
        vmovupd %ymm0, (%r12,%rdi,8)
        addq    $4, %rdi
        jmp     .Lp2_vec
.Lp2_tail:
        movq    %rbp, %r11
        andq    $3, %r11
        jz      .Lp2_next
.Lp2_tl:
        vmovsd  (%rax,%rdi,8), %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4     /* (beta*A[j][i]) */
        vmulsd  %xmm3, %xmm4, %xmm4     /* * y[j]         */
        vmovsd  (%r12,%rdi,8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r12,%rdi,8)
        incq    %rdi
        decq    %r11
        jnz     .Lp2_tl
.Lp2_next:
        movq    %rbp, %r11
        shlq    $3, %r11
        addq    %r11, %rax
        incq    %rsi
        cmpq    %rbp, %rsi
        jb      .Lp2_row

/* ================= phase 3: x[i] += z[i] ============================= */
        xorl    %edi, %edi
        movq    %rbp, %r11
        andq    $-4, %r11
.Lp3_vec:
        cmpq    %r11, %rdi
        jae     .Lp3_tail
        vmovupd (%r15,%rdi,8), %ymm0
        vaddpd  (%r12,%rdi,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rdi,8)
        addq    $4, %rdi
        jmp     .Lp3_vec
.Lp3_tail:
        movq    %rbp, %r11
        andq    $3, %r11
        jz      .Lp3_done
.Lp3_tl:
        vmovsd  (%r15,%rdi,8), %xmm0
        vaddsd  (%r12,%rdi,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rdi,8)
        incq    %rdi
        decq    %r11
        jnz     .Lp3_tl
.Lp3_done:

/* ================= phase 4: w[i] += alpha*A[i][j]*x[j] =============== */
        movq    %rbx, %rax              /* rax = row i of A               */
        xorl    %esi, %esi              /* rsi = i                        */
.Lp4_row:
        vmovsd  (%r13,%rsi,8), %xmm5    /* acc = w[i] */
        xorl    %edi, %edi              /* rdi = j                        */
        movq    %rbp, %r11
        andq    $-4, %r11
.Lp4_vec:
        cmpq    %r11, %rdi
        jae     .Lp4_tail
        vmulpd  (%rax,%rdi,8), %ymm9, %ymm0    /* alpha*A[i][j..j+3] */
        vmulpd  (%r12,%rdi,8), %ymm0, %ymm0    /* * x[j..j+3]        */
        vextractf128 $1, %ymm0, %xmm1         /* lanes 2,3 (before low reuse) */
        vaddsd  %xmm0, %xmm5, %xmm5           /* acc += lane0 (j+0) */
        vunpckhpd %xmm0, %xmm0, %xmm0         /* both lanes = lane1 */
        vaddsd  %xmm0, %xmm5, %xmm5           /* acc += lane1 (j+1) */
        vaddsd  %xmm1, %xmm5, %xmm5           /* acc += lane2 (j+2) */
        vunpckhpd %xmm1, %xmm1, %xmm1         /* both lanes = lane3 */
        vaddsd  %xmm1, %xmm5, %xmm5           /* acc += lane3 (j+3) */
        addq    $4, %rdi
        jmp     .Lp4_vec
.Lp4_tail:
        movq    %rbp, %r11
        andq    $3, %r11
        jz      .Lp4_store
.Lp4_tl:
        vmovsd  (%rax,%rdi,8), %xmm3
        vmulsd  %xmm9, %xmm3, %xmm3     /* alpha*A[i][j] */
        vmulsd  (%r12,%rdi,8), %xmm3, %xmm3   /* * x[j]  */
        vaddsd  %xmm3, %xmm5, %xmm5
        incq    %rdi
        decq    %r11
        jnz     .Lp4_tl
.Lp4_store:
        vmovsd  %xmm5, (%r13,%rsi,8)    /* w[i] = acc */
        movq    %rbp, %r11
        shlq    $3, %r11
        addq    %r11, %rax
        incq    %rsi
        cmpq    %rbp, %rsi
        jb      .Lp4_row

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
