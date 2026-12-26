/* gemver: A += u1*v1' + u2*v2';  x += beta*A'*y;  x += z;  w += alpha*A*x
 *
 * System V AMD64 arguments:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2
 *   r9  = v2
 *   56(%rsp) = w    (after 6 pushes)
 *   64(%rsp) = x
 *   72(%rsp) = y
 *   80(%rsp) = z
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %r12          /* w */
        movq    64(%rsp), %r13          /* x */
        movq    72(%rsp), %r14          /* y */
        movq    80(%rsp), %r15          /* z */

        movq    %rdi, %rbp              /* n */
        movq    %rsi, %rbx              /* A */

        vbroadcastsd %xmm0, %ymm14      /* alpha */
        vbroadcastsd %xmm1, %ymm15      /* beta  */

        testq   %rbp, %rbp
        jle     .Lret

/* ---------------- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] --------- */
        xorq    %r10, %r10              /* i = 0 */
.L1_i:
        cmpq    %rbp, %r10
        jge     .L1_done

        movq    %r10, %rax
        imulq   %rbp, %rax
        leaq    (%rbx,%rax,8), %r11     /* &A[i*n] */

        vbroadcastsd (%rdx,%r10,8), %ymm0       /* u1[i] */
        vbroadcastsd (%r8,%r10,8), %ymm1        /* u2[i] */

        movq    %rbp, %rsi
        andq    $-4, %rsi
        xorq    %rax, %rax              /* j = 0 */
.L1_j4:
        cmpq    %rsi, %rax
        jge     .L1_j1
        vmovupd (%rcx,%rax,8), %ymm2            /* v1[j..] */
        vmulpd  %ymm0, %ymm2, %ymm2             /* u1[i]*v1[j] */
        vmovupd (%r11,%rax,8), %ymm4            /* A */
        vaddpd  %ymm2, %ymm4, %ymm4             /* A + u1*v1 */
        vmovupd (%r9,%rax,8), %ymm3             /* v2[j..] */
        vmulpd  %ymm1, %ymm3, %ymm3             /* u2[i]*v2[j] */
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .L1_j4
.L1_j1:
        cmpq    %rbp, %rax
        jge     .L1_inext
        vmovsd  (%rcx,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r11,%rax,8), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r9,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        jmp     .L1_j1
.L1_inext:
        incq    %r10
        jmp     .L1_i
.L1_done:

/* ------------- Phase 2: x[i] += beta*A[j][i]*y[j]  (j outer) ------------ */
        xorq    %r10, %r10              /* j = 0 */
.L2_j:
        cmpq    %rbp, %r10
        jge     .L2_done

        movq    %r10, %rax
        imulq   %rbp, %rax
        leaq    (%rbx,%rax,8), %r11     /* &A[j*n] */

        vbroadcastsd (%r14,%r10,8), %ymm1       /* y[j] */

        movq    %rbp, %rsi
        andq    $-8, %rsi
        xorq    %rax, %rax              /* i = 0 */
.L2_i8:
        cmpq    %rsi, %rax
        jge     .L2_i4set
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd 32(%r11,%rax,8), %ymm3
        vmulpd  %ymm15, %ymm2, %ymm2            /* beta*A */
        vmulpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2             /* *y[j] */
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd 32(%r13,%rax,8), %ymm5
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm4, (%r13,%rax,8)
        vmovupd %ymm5, 32(%r13,%rax,8)
        addq    $8, %rax
        jmp     .L2_i8
.L2_i4set:
        movq    %rbp, %rsi
        andq    $-4, %rsi
.L2_i4:
        cmpq    %rsi, %rax
        jge     .L2_i1
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd (%r13,%rax,8), %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L2_i4
.L2_i1:
        cmpq    %rbp, %rax
        jge     .L2_jnext
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r13,%rax,8), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .L2_i1
.L2_jnext:
        incq    %r10
        jmp     .L2_j
.L2_done:

/* --------------------- Phase 3: x[i] += z[i] ---------------------------- */
        movq    %rbp, %rsi
        andq    $-4, %rsi
        xorq    %rax, %rax
.L3_4:
        cmpq    %rsi, %rax
        jge     .L3_1
        vmovupd (%r13,%rax,8), %ymm2
        vaddpd  (%r15,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L3_4
.L3_1:
        cmpq    %rbp, %rax
        jge     .L3_done
        vmovsd  (%r13,%rax,8), %xmm2
        vaddsd  (%r15,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     .L3_1
.L3_done:

/* ------------- Phase 4: w[i] += alpha*A[i][j]*x[j] (row dot) ------------ */
        xorq    %r10, %r10              /* i = 0 */
.L4_i:
        cmpq    %rbp, %r10
        jge     .L4_done

        movq    %r10, %rax
        imulq   %rbp, %rax
        leaq    (%rbx,%rax,8), %r11     /* &A[i*n] */

        vxorpd  %ymm2, %ymm2, %ymm2     /* acc0 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc1 */

        movq    %rbp, %rsi
        andq    $-8, %rsi
        xorq    %rax, %rax              /* j = 0 */
.L4_j8:
        cmpq    %rsi, %rax
        jge     .L4_j4set
        vmovupd (%r11,%rax,8), %ymm4
        vmovupd 32(%r11,%rax,8), %ymm5
        vmulpd  %ymm14, %ymm4, %ymm4            /* alpha*A */
        vmulpd  %ymm14, %ymm5, %ymm5
        vmovupd (%r13,%rax,8), %ymm6
        vmovupd 32(%r13,%rax,8), %ymm7
        vmulpd  %ymm6, %ymm4, %ymm4             /* *x[j] */
        vmulpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $8, %rax
        jmp     .L4_j8
.L4_j4set:
        vaddpd  %ymm3, %ymm2, %ymm2
        movq    %rbp, %rsi
        andq    $-4, %rsi
.L4_j4:
        cmpq    %rsi, %rax
        jge     .L4_hsum
        vmovupd (%r11,%rax,8), %ymm4
        vmulpd  %ymm14, %ymm4, %ymm4
        vmovupd (%r13,%rax,8), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .L4_j4
.L4_hsum:
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
.L4_j1:
        cmpq    %rbp, %rax
        jge     .L4_store
        vmovsd  (%r11,%rax,8), %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vmulsd  (%r13,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        incq    %rax
        jmp     .L4_j1
.L4_store:
        vaddsd  (%r12,%r10,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%r10,8)
        incq    %r10
        jmp     .L4_i
.L4_done:

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
