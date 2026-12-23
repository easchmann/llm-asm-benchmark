/* gemver: A = A + u1*v1^T + u2*v2^T ; x = x + beta*A^T*y + z ; w = w + alpha*A*x
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2
 *   r9  = v2
 *   16(%rbp) = w
 *   24(%rbp) = x
 *   32(%rbp) = y
 *   40(%rbp) = z
 */
        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* load stack arguments */
        movq    16(%rbp), %r12          /* w */
        movq    24(%rbp), %r13          /* x */
        movq    32(%rbp), %r14          /* y */
        movq    40(%rbp), %r15          /* z */

        /* keep alpha / beta broadcast in ymm14 / ymm15 */
        vbroadcastsd %xmm0, %ymm14      /* alpha */
        vbroadcastsd %xmm1, %ymm15      /* beta  */

        testq   %rdi, %rdi
        jle     .Lret

        movq    %rdi, %rbx
        andq    $-4, %rbx               /* rbx = n & ~3  (vector trip count) */

/* ------------------------------------------------------------------ */
/* Step 1: A += u1*v1^T + u2*v2^T                                      */
/* ------------------------------------------------------------------ */
        xorq    %rax, %rax              /* i = 0 */
        movq    %rsi, %r10              /* row pointer */
.L1_i:
        cmpq    %rdi, %rax
        jge     .L1_done
        vbroadcastsd (%rdx,%rax,8), %ymm0       /* u1[i] */
        vbroadcastsd (%r8,%rax,8), %ymm1        /* u2[i] */
        xorq    %r11, %r11                      /* j = 0 */
.L1_j4:
        cmpq    %rbx, %r11
        jge     .L1_jt
        vmovupd (%rcx,%r11,8), %ymm2            /* v1[j..j+3] */
        vmovupd (%r9,%r11,8), %ymm3             /* v2[j..j+3] */
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  (%r10,%r11,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r10,%r11,8)
        addq    $4, %r11
        jmp     .L1_j4
.L1_jt:
        cmpq    %rdi, %r11
        jge     .L1_jd
        vmovsd  (%rcx,%r11,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r9,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  (%r10,%r11,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r11,8)
        incq    %r11
        jmp     .L1_jt
.L1_jd:
        leaq    (%r10,%rdi,8), %r10             /* next row */
        incq    %rax
        jmp     .L1_i
.L1_done:

/* ------------------------------------------------------------------ */
/* Step 2a: x += z                                                     */
/* ------------------------------------------------------------------ */
        xorq    %r11, %r11
.L2a_4:
        cmpq    %rbx, %r11
        jge     .L2a_t
        vmovupd (%r13,%r11,8), %ymm0
        vaddpd  (%r15,%r11,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%r11,8)
        addq    $4, %r11
        jmp     .L2a_4
.L2a_t:
        cmpq    %rdi, %r11
        jge     .L2b
        vmovsd  (%r13,%r11,8), %xmm0
        vaddsd  (%r15,%r11,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%r11,8)
        incq    %r11
        jmp     .L2a_t

/* ------------------------------------------------------------------ */
/* Step 2b: x += beta * A^T * y   (row-wise axpy over x)               */
/* ------------------------------------------------------------------ */
.L2b:
        xorq    %rax, %rax              /* i = 0 */
        movq    %rsi, %r10              /* row pointer */
.L2_i:
        cmpq    %rdi, %rax
        jge     .L2_done
        vbroadcastsd (%r14,%rax,8), %ymm1       /* y[i] */
        vmulpd  %ymm15, %ymm1, %ymm1            /* beta*y[i] */
        xorq    %r11, %r11
.L2_j4:
        cmpq    %rbx, %r11
        jge     .L2_jt
        vmovupd (%r10,%r11,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r13,%r11,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%r11,8)
        addq    $4, %r11
        jmp     .L2_j4
.L2_jt:
        cmpq    %rdi, %r11
        jge     .L2_jd
        vmovsd  (%r10,%r11,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r13,%r11,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%r11,8)
        incq    %r11
        jmp     .L2_jt
.L2_jd:
        leaq    (%r10,%rdi,8), %r10
        incq    %rax
        jmp     .L2_i
.L2_done:

/* ------------------------------------------------------------------ */
/* Step 3: w += alpha * A * x   (row dot products)                     */
/* ------------------------------------------------------------------ */
        xorq    %rax, %rax
        movq    %rsi, %r10
.L3_i:
        cmpq    %rdi, %rax
        jge     .L3_done
        vxorpd  %ymm2, %ymm2, %ymm2             /* acc0 */
        vxorpd  %ymm4, %ymm4, %ymm4             /* acc1 */
        xorq    %r11, %r11

        /* two-way unrolled vector loop (8 doubles per iteration) */
        movq    %rdi, %r8
        andq    $-8, %r8
.L3_j8:
        cmpq    %r8, %r11
        jge     .L3_j4
        vmovupd (%r10,%r11,8), %ymm3
        vmulpd  (%r13,%r11,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd 32(%r10,%r11,8), %ymm5
        vmulpd  32(%r13,%r11,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $8, %r11
        jmp     .L3_j8
.L3_j4:
        cmpq    %rbx, %r11
        jge     .L3_red
        vmovupd (%r10,%r11,8), %ymm3
        vmulpd  (%r13,%r11,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %r11
        jmp     .L3_j4
.L3_red:
        vaddpd  %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2             /* low lane = total */
.L3_tl:
        cmpq    %rdi, %r11
        jge     .L3_jd
        vmovsd  (%r10,%r11,8), %xmm3
        vmulsd  (%r13,%r11,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %r11
        jmp     .L3_tl
.L3_jd:
        vmulsd  %xmm14, %xmm2, %xmm2            /* alpha * dot */
        vaddsd  (%r12,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rax,8)
        leaq    (%r10,%rdi,8), %r10
        incq    %rax
        jmp     .L3_i
.L3_done:

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
