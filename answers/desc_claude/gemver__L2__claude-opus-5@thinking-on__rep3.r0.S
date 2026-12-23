/* gemver: A += u1*v1^T + u2*v2^T ; x += beta*A^T*y + z ; w += alpha*A*x
 *
 * SysV args:
 *   rdi = n
 *   xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   stack: w, x, y, z
 */
        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %r12          /* w */
        movq    64(%rsp), %r13          /* x */
        movq    72(%rsp), %r14          /* y */
        movq    80(%rsp), %r15          /* z */

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r11
        andq    $-4, %r11               /* n4 = n & ~3 */

/* ------------------------------------------------------------------ *
 *  x = x + z                                                          *
 * ------------------------------------------------------------------ */
        xorq    %r10, %r10
        testq   %r11, %r11
        je      .Lxz_tail
        .p2align 4
.Lxz_4:
        vmovupd (%r13,%r10,8), %ymm2
        vaddpd  (%r15,%r10,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lxz_4
.Lxz_tail:
        cmpq    %rdi, %r10
        jae     .Lxz_done
.Lxz_1:
        vmovsd  (%r13,%r10,8), %xmm2
        vaddsd  (%r15,%r10,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%r10,8)
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lxz_1
.Lxz_done:

/* ------------------------------------------------------------------ *
 *  Fused pass over A:                                                 *
 *     A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                            *
 *     x[j]    += (beta*y[i]) * A[i][j]      (new value of A)          *
 * ------------------------------------------------------------------ */
        movq    %rsi, %rax              /* row pointer */
        xorq    %rbx, %rbx              /* i */
        .p2align 4
.LA_i:
        vbroadcastsd (%rdx,%rbx,8), %ymm3       /* u1[i] */
        vbroadcastsd (%r8,%rbx,8), %ymm4        /* u2[i] */
        vmovsd  (%r14,%rbx,8), %xmm5            /* y[i]  */
        vmulsd  %xmm1, %xmm5, %xmm5             /* beta*y[i] */
        vbroadcastsd %xmm5, %ymm5

        xorq    %r10, %r10
        testq   %r11, %r11
        je      .LA_tail
        .p2align 4
.LA_j4:
        vmovupd (%rcx,%r10,8), %ymm6
        vmulpd  %ymm3, %ymm6, %ymm6             /* u1[i]*v1[j] */
        vmovupd (%r9,%r10,8), %ymm7
        vmulpd  %ymm4, %ymm7, %ymm7             /* u2[i]*v2[j] */
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  (%rax,%r10,8), %ymm6, %ymm6     /* new A */
        vmovupd %ymm6, (%rax,%r10,8)
        vmulpd  %ymm5, %ymm6, %ymm6
        vaddpd  (%r13,%r10,8), %ymm6, %ymm6
        vmovupd %ymm6, (%r13,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .LA_j4
.LA_tail:
        cmpq    %rdi, %r10
        jae     .LA_next
.LA_j1:
        vmovsd  (%rcx,%r10,8), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vmovsd  (%r9,%r10,8), %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  (%rax,%r10,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%rax,%r10,8)
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  (%r13,%r10,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r13,%r10,8)
        incq    %r10
        cmpq    %rdi, %r10
        jb      .LA_j1
.LA_next:
        leaq    (%rax,%rdi,8), %rax
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .LA_i

/* ------------------------------------------------------------------ *
 *  w = w + alpha * A * x                                              *
 * ------------------------------------------------------------------ */
        movq    %rdi, %r11
        andq    $-8, %r11               /* n8 = n & ~7 */
        movq    %rdi, %rbp
        andq    $-4, %rbp               /* n4 = n & ~3 */
        movq    %rsi, %rax
        xorq    %rbx, %rbx
        .p2align 4
.LW_i:
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %r10, %r10
        testq   %r11, %r11
        je      .LW_4
        .p2align 4
.LW_j8:
        vmovupd (%rax,%r10,8), %ymm4
        vmulpd  (%r13,%r10,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 32(%rax,%r10,8), %ymm5
        vmulpd  32(%r13,%r10,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $8, %r10
        cmpq    %r11, %r10
        jb      .LW_j8
.LW_4:
        cmpq    %rbp, %r10
        jae     .LW_hsum
        vmovupd (%rax,%r10,8), %ymm4
        vmulpd  (%r13,%r10,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $4, %r10
.LW_hsum:
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        cmpq    %rdi, %r10
        jae     .LW_fin
.LW_j1:
        vmovsd  (%rax,%r10,8), %xmm4
        vmulsd  (%r13,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        incq    %r10
        cmpq    %rdi, %r10
        jb      .LW_j1
.LW_fin:
        vmulsd  %xmm0, %xmm2, %xmm2             /* alpha * dot */
        vaddsd  (%r12,%rbx,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rbx,8)
        leaq    (%rax,%rdi,8), %rax
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .LW_i

.Ldone:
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
