/* call-id: 590903 */
/* void gemver(long n, double alpha, double beta, double *A,
               const double *u1, const double *v1,
               const double *u2, const double *v2,
               double *w, double *x, const double *y, const double *z)

   Arguments (System V AMD64):
     rdi = n
     xmm0 = alpha
     xmm1 = beta
     rsi = A
     rdx = u1
     rcx = v1
     r8  = u2
     r9  = v2
     8(rsp)  = w
     16(rsp) = x
     24(rsp) = y
     32(rsp) = z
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

        /* Load stack arguments: return addr at 8(%rbp), args from 16(%rbp) */
        movq    16(%rbp), %r10          /* w */
        movq    24(%rbp), %r11          /* x */
        movq    32(%rbp), %r12          /* y */
        movq    40(%rbp), %r13          /* z */

        /* Save pointers in callee-saved / stable registers */
        movq    %rdi, %r14              /* n */
        movq    %rsi, %r15              /* A */
        movq    %rdx, %rbx              /* u1 */
        /* rcx = v1, r8 = u2, r9 = v2 kept as is */

        testq   %r14, %r14
        jle     .Ldone

        /* Save alpha/beta to stack slots (xmm regs get clobbered) */
        subq    $32, %rsp
        vmovsd  %xmm0, -0(%rsp)         /* alpha */
        vmovsd  %xmm1, 8(%rsp)          /* beta  */

/* ============================================================
   Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
   ============================================================ */
        xorq    %rax, %rax              /* i = 0 */
        movq    %r15, %rsi              /* row pointer = A */

.Lp1_row:
        vbroadcastsd (%rbx,%rax,8), %ymm0       /* u1[i] */
        vbroadcastsd (%r8,%rax,8), %ymm1        /* u2[i] */

        xorq    %rdx, %rdx              /* j = 0 */
        movq    %r14, %rdi
        andq    $-4, %rdi               /* n rounded down to multiple of 4 */
        jz      .Lp1_tail

.Lp1_vec:
        vmovupd (%rcx,%rdx,8), %ymm2            /* v1[j..j+3] */
        vmovupd (%r9,%rdx,8), %ymm3             /* v2[j..j+3] */
        vmovupd (%rsi,%rdx,8), %ymm4            /* A[i][j..j+3] */
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi,%rdx,8)
        addq    $4, %rdx
        cmpq    %rdi, %rdx
        jl      .Lp1_vec

.Lp1_tail:
        cmpq    %r14, %rdx
        jge     .Lp1_row_done
.Lp1_tail_loop:
        vmovsd  (%rcx,%rdx,8), %xmm2
        vmovsd  (%r9,%rdx,8), %xmm3
        vmovsd  (%rsi,%rdx,8), %xmm4
        vmulsd  %xmm0, %xmm2, %xmm2
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi,%rdx,8)
        incq    %rdx
        cmpq    %r14, %rdx
        jl      .Lp1_tail_loop

.Lp1_row_done:
        leaq    (%rsi,%r14,8), %rsi     /* advance to next row */
        incq    %rax
        cmpq    %r14, %rax
        jl      .Lp1_row

/* ============================================================
   Phase 2:  x[j] += beta * sum_i A[i][j]*y[i] + z[j]
   Done as: for each i, x[0..n-1] += (beta*y[i]) * A[i][0..n-1]
   then     x[j] += z[j]
   ============================================================ */
        vbroadcastsd 8(%rsp), %ymm5     /* beta */

        xorq    %rax, %rax              /* i = 0 */
        movq    %r15, %rsi              /* row pointer = A */

.Lp2_row:
        vbroadcastsd (%r12,%rax,8), %ymm0       /* y[i] */
        vmulpd  %ymm5, %ymm0, %ymm0             /* beta*y[i] */

        xorq    %rdx, %rdx
        movq    %r14, %rdi
        andq    $-4, %rdi
        jz      .Lp2_tail

.Lp2_vec:
        vmovupd (%rsi,%rdx,8), %ymm2            /* A[i][j..] */
        vmovupd (%r11,%rdx,8), %ymm3            /* x[j..] */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rdx,8)
        addq    $4, %rdx
        cmpq    %rdi, %rdx
        jl      .Lp2_vec

.Lp2_tail:
        cmpq    %r14, %rdx
        jge     .Lp2_row_done
.Lp2_tail_loop:
        vmovsd  (%rsi,%rdx,8), %xmm2
        vmovsd  (%r11,%rdx,8), %xmm3
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rdx,8)
        incq    %rdx
        cmpq    %r14, %rdx
        jl      .Lp2_tail_loop

.Lp2_row_done:
        leaq    (%rsi,%r14,8), %rsi
        incq    %rax
        cmpq    %r14, %rax
        jl      .Lp2_row

        /* x[j] += z[j] */
        xorq    %rdx, %rdx
        movq    %r14, %rdi
        andq    $-4, %rdi
        jz      .Lp2z_tail
.Lp2z_vec:
        vmovupd (%r11,%rdx,8), %ymm0
        vmovupd (%r13,%rdx,8), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx,8)
        addq    $4, %rdx
        cmpq    %rdi, %rdx
        jl      .Lp2z_vec
.Lp2z_tail:
        cmpq    %r14, %rdx
        jge     .Lp3
.Lp2z_tail_loop:
        vmovsd  (%r11,%rdx,8), %xmm0
        vmovsd  (%r13,%rdx,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rdx,8)
        incq    %rdx
        cmpq    %r14, %rdx
        jl      .Lp2z_tail_loop

/* ============================================================
   Phase 3:  w[i] += alpha * sum_j A[i][j]*x[j]
   ============================================================ */
.Lp3:
        vbroadcastsd -0(%rsp), %ymm6    /* alpha */

        xorq    %rax, %rax              /* i = 0 */
        movq    %r15, %rsi              /* row pointer */

.Lp3_row:
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc vector */
        vxorpd  %xmm4, %xmm4, %xmm4     /* scalar acc */

        xorq    %rdx, %rdx
        movq    %r14, %rdi
        andq    $-4, %rdi
        jz      .Lp3_tail

.Lp3_vec:
        vmovupd (%rsi,%rdx,8), %ymm2
        vmovupd (%r11,%rdx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rdx
        cmpq    %rdi, %rdx
        jl      .Lp3_vec

.Lp3_tail:
        cmpq    %r14, %rdx
        jge     .Lp3_reduce
.Lp3_tail_loop:
        vmovsd  (%rsi,%rdx,8), %xmm2
        vmovsd  (%r11,%rdx,8), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        incq    %rdx
        cmpq    %r14, %rdx
        jl      .Lp3_tail_loop

.Lp3_reduce:
        /* horizontal sum of ymm0 into xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0

        /* w[i] += alpha * acc */
        vmulsd  -0(%rsp), %xmm0, %xmm0
        vaddsd  (%r10,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)

        leaq    (%rsi,%r14,8), %rsi
        incq    %rax
        cmpq    %r14, %rax
        jl      .Lp3_row

        addq    $32, %rsp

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
