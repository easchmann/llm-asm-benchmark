/* gemver -- x86-64 (System V ABI), GNU as, AT&T syntax.
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * Register map (kept for the whole function; no calls are made):
 *   rdi = n
 *   rsi = A      rdx = u1     rcx = v1    r8 = u2     r9 = v2
 *   xmm0 = alpha xmm1 = beta
 *   r10 = w      r11 = x      rbx = y     r12 = z
 *   r13 = pointer to current row of A   r14 = row index
 *   rax = column index                  r15 = n & -4 (vector length)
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

        /* 5 pushed registers (40 bytes): stack args move 8->48, 16->56,
           24->64, 32->72 */
        movq    48(%rsp), %r10              /* w */
        movq    56(%rsp), %r11              /* x */
        movq    64(%rsp), %rbx              /* y */
        movq    72(%rsp), %r12              /* z */

        movq    %rdi, %r15
        andq    $-4, %r15                   /* r15 = n & ~3 */

/* ------------------------------------------------------------------
   1)  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
   ------------------------------------------------------------------ */
        xorq    %r14, %r14
        movq    %rsi, %r13
        .p2align 4
.Lrow1:
        cmpq    %rdi, %r14
        jge     .Lend1

        vbroadcastsd (%rdx,%r14,8), %ymm2          /* u1[i] */
        vbroadcastsd (%r8,%r14,8), %ymm3           /* u2[i] */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jge     .Ltail1
        .p2align 4
.Lvec1:
        vmovupd (%rcx,%rax,8), %ymm4               /* v1[j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4                /* u1[i]*v1[j] */
        vmovupd (%r9,%rax,8), %ymm5                /* v2[j..j+3] */
        vmulpd  %ymm3, %ymm5, %ymm5                /* u2[i]*v2[j] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  (%r13,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec1

.Ltail1:
        cmpq    %rdi, %rax
        jge     .Lnext1
.Ls1:
        vmovsd  (%rdx,%r14,8), %xmm4               /* u1[i] */
        vmulsd  (%rcx,%rax,8), %xmm4, %xmm4
        vmovsd  (%r8,%r14,8), %xmm5                /* u2[i] */
        vmulsd  (%r9,%rax,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls1

.Lnext1:
        incq    %r14
        leaq    (%r13,%rdi,8), %r13                /* next row of A */
        jmp     .Lrow1
.Lend1:

/* ------------------------------------------------------------------
   2)  x[c] += beta * y[r] * A[r][c]      ( == x[i] += beta*(A^T y)[i] )
   ------------------------------------------------------------------ */
        xorq    %r14, %r14
        movq    %rsi, %r13
        .p2align 4
.Lrow2:
        cmpq    %rdi, %r14
        jge     .Lend2

        vmovsd  (%rbx,%r14,8), %xmm5               /* y[r] */
        vmulsd  %xmm1, %xmm5, %xmm5                /* beta * y[r] */
        vbroadcastsd %xmm5, %ymm5                  /* 4 lanes of beta*y[r] */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jge     .Ltail2
        .p2align 4
.Lvec2:
        vmovupd (%r13,%rax,8), %ymm4               /* A[r][c..c+3] */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  (%r11,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec2

.Ltail2:
        cmpq    %rdi, %rax
        jge     .Lnext2
.Ls2:
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  %xmm5, %xmm4, %xmm4                /* xmm5 low lane = beta*y[r] */
        vaddsd  (%r11,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls2

.Lnext2:
        incq    %r14
        leaq    (%r13,%rdi,8), %r13
        jmp     .Lrow2
.Lend2:

/* ------------------------------------------------------------------
   3)  x[i] += z[i]
   ------------------------------------------------------------------ */
        xorq    %rax, %rax
        cmpq    %r15, %rax
        jge     .Ltail3
        .p2align 4
.Lvec3:
        vmovupd (%r11,%rax,8), %ymm4
        vaddpd  (%r12,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec3

.Ltail3:
        cmpq    %rdi, %rax
        jge     .Lend3
.Ls3:
        vmovsd  (%r11,%rax,8), %xmm4
        vaddsd  (%r12,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls3
.Lend3:

/* ------------------------------------------------------------------
   4)  w[i] += alpha * sum_j A[i][j]*x[j]
   ------------------------------------------------------------------ */
        xorq    %r14, %r14
        movq    %rsi, %r13
        .p2align 4
.Lrow4:
        cmpq    %rdi, %r14
        jge     .Lend4

        vxorpd  %ymm6, %ymm6, %ymm6               /* 4 partial sums */
        vxorpd  %ymm7, %ymm7, %ymm7               /* scalar tail sum (low lane) */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jge     .Ltail4
        .p2align 4
.Lvec4:
        vmovupd (%r13,%rax,8), %ymm4               /* A[i][j..j+3] */
        vmovupd (%r11,%rax,8), %ymm5               /* x[j..j+3] */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm6, %ymm6
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec4

.Ltail4:
        cmpq    %rdi, %rax
        jge     .Lred4
.Ls4:
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%r11,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls4

.Lred4:
        vextractf128 $1, %ymm6, %xmm4              /* [c, d] */
        vaddpd  %xmm4, %xmm6, %xmm6                /* [a+c, b+d] */
        vunpckhpd %xmm6, %xmm6, %xmm4              /* [b+d, ...] */
        vaddsd  %xmm4, %xmm6, %xmm6                /* a+b+c+d */
        vaddsd  %xmm7, %xmm6, %xmm6                /* + scalar tail */
        vmulsd  %xmm0, %xmm6, %xmm6                /* alpha * dot */
        vaddsd  (%r10,%r14,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r10,%r14,8)

        incq    %r14
        leaq    (%r13,%rdi,8), %r13
        jmp     .Lrow4
.Lend4:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
