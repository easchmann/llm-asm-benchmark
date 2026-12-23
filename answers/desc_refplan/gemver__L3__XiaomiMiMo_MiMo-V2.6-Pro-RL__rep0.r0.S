/*
 * gemver
 *
 *   A += u1*v1^T + u2*v2^T          (element (i,j): A[i][j] += u1[i]*v1[j] + u2[i]*v2[j])
 *   x += beta * A^T * y + z
 *   w += alpha * A * x              (with the updated A and x)
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   stack: w, x, y, z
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

        /* after 5 pushes the stack arguments moved up by 40 bytes */
        movq    48(%rsp), %r10          /* r10 = w */
        movq    56(%rsp), %r11          /* r11 = x */
        movq    64(%rsp), %rbx          /* rbx = y */
        movq    72(%rsp), %r12          /* r12 = z */

        movq    %rdi, %r15
        andq    $-4, %r15               /* r15 = n & -4  (vector limit) */

        /* ============ 1)  A += u1*v1^T + u2*v2^T ============ */
        movq    %rsi, %r13              /* r13 = &A[i][0]          */
        movq    %rdi, %r14              /* rows remaining          */

.Lrow1:
        vbroadcastsd (%rdx), %ymm2      /* ymm2 = 4 x u1[i]        */
        vbroadcastsd (%r8),  %ymm3      /* ymm3 = 4 x u2[i]        */
        xorq    %rax, %rax
        testq   %r15, %r15
        jz      .Ltail1

.Lvec1:
        vmovupd (%r13,%rax,8), %ymm4    /* A[i][j..j+3]            */
        vmovupd (%rcx,%rax,8), %ymm5    /* v1[j..j+3]              */
        vmovupd (%r9 ,%rax,8), %ymm6    /* v2[j..j+3]              */
        vmulpd  %ymm2, %ymm5, %ymm7     /* u1[i]*v1[j]             */
        vaddpd  %ymm7, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm6, %ymm7     /* u2[i]*v2[j]             */
        vaddpd  %ymm7, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec1

.Ltail1:
        cmpq    %rdi, %rax
        jae     .Lend1
.Ls1:                                   /* scalar remainder        */
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm4, %xmm4
        vmulsd  (%r9 ,%rax,8), %xmm3, %xmm7
        vaddsd  %xmm7, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ls1

.Lend1:
        addq    $8, %rdx                /* &u1[i+1]                */
        addq    $8, %r8                 /* &u2[i+1]                */
        leaq    (%r13,%rdi,8), %r13     /* next row of A           */
        decq    %r14
        jnz     .Lrow1

        /* ============ 2)  x += beta * A^T * y  (using updated A) ============ */
        movq    %rsi, %r13              /* r13 = &A[i][0]          */
        movq    %rdi, %r14              /* rows remaining          */

.Lrow2:
        vmulsd  (%rbx), %xmm1, %xmm2    /* t = beta * y[i]         */
        vbroadcastsd %xmm2, %ymm2       /* ymm2 = 4 x t            */
        xorq    %rax, %rax
        testq   %r15, %r15
        jz      .Ltail2

.Lvec2:
        vmovupd (%r11,%rax,8), %ymm4    /* x[j..j+3]               */
        vmovupd (%r13,%rax,8), %ymm5    /* A[i][j..j+3]            */
        vmulpd  %ymm2, %ymm5, %ymm5     /* t * A[i][j]             */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec2

.Ltail2:
        cmpq    %rdi, %rax
        jae     .Lend2
.Ls2:
        vmulsd  (%r13,%rax,8), %xmm2, %xmm5
        vaddsd  (%r11,%rax,8), %xmm5, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ls2

.Lend2:
        addq    $8, %rbx                /* &y[i+1]                 */
        leaq    (%r13,%rdi,8), %r13     /* next row of A           */
        decq    %r14
        jnz     .Lrow2

        /* ============ 3)  x += z ============ */
        xorq    %rax, %rax
        testq   %r15, %r15
        jz      .Ltail3

.Lvec3:
        vmovupd (%r11,%rax,8), %ymm4
        vmovupd (%r12,%rax,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec3

.Ltail3:
        cmpq    %rdi, %rax
        jae     .Lend3
.Ls3:
        vmovsd  (%r11,%rax,8), %xmm4
        vaddsd  (%r12,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ls3

.Lend3:

        /* ============ 4)  w += alpha * A * x  (updated A and x) ============ */
        movq    %rsi, %r13              /* r13 = &A[i][0]          */
        movq    %rdi, %r14              /* rows remaining          */

.Lrow4:
        xorq    %rax, %rax
        vxorpd  %ymm5, %ymm5, %ymm5     /* 4-lane accumulator      */
        testq   %r15, %r15
        jz      .Lred4

.Lvec4:
        vmovupd (%r13,%rax,8), %ymm2    /* A[i][j..j+3]            */
        vmovupd (%r11,%rax,8), %ymm3    /* x[j..j+3]               */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec4

.Lred4:                                 /* horizontal reduction    */
        vextractf128 $1, %ymm5, %xmm2   /* high 128 bits           */
        vaddpd  %xmm5, %xmm2, %xmm3     /* 2 partial sums          */
        vunpckhpd %xmm3, %xmm3, %xmm4   /* xmm4[0] = xmm3[1]       */
        vaddsd  %xmm3, %xmm4, %xmm5     /* scalar accumulator      */

        cmpq    %rdi, %rax
        jae     .Ldot4
.Ls4:                                   /* scalar remainder        */
        vmovsd  (%r11,%rax,8), %xmm2    /* x[j]                    */
        vmulsd  (%r13,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ls4

.Ldot4:
        vmulsd  %xmm5, %xmm0, %xmm5     /* alpha * dot(A[i],x)     */
        vaddsd  (%r10), %xmm5, %xmm4    /* w[i] + ...              */
        vmovsd  %xmm4, (%r10)
        addq    $8, %r10                /* &w[i+1]                 */
        leaq    (%r13,%rdi,8), %r13     /* next row of A           */
        decq    %r14
        jnz     .Lrow4

        /* ============ done ============ */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
