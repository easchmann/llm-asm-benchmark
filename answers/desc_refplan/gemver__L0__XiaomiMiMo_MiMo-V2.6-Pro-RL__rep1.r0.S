/*
 * gemver (PolyBench kernel):
 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    += beta * A[j][i] * y[j]
 *   x[i]    += z[i]
 *   w[i]    += alpha * A[i][j] * x[j]
 *
 * x86-64 Linux, System V ABI.  AVX/AVX2 (no AVX-512), no external calls.
 *
 * Argument registers: rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 * xmm0 = alpha, xmm1 = beta.  Stack (after the return address):
 *   8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z.
 *
 * Persistent registers:
 *   r10 = w, r11 = x, rbx = y, r12 = z
 *   r13 = current row of A, r14 = row index, rax = column index,
 *   r15 = n & ~3 (number of elements handled by the vectorized code),
 *   rdi = n, xmm0 = alpha, xmm1 = beta.
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 5 registers = 40 bytes: stack args move to 48, 56, 64, 72. */
        movq    48(%rsp), %r10              /* w */
        movq    56(%rsp), %r11              /* x */
        movq    64(%rsp), %rbx              /* y */
        movq    72(%rsp), %r12              /* z */

        movq    %rdi, %r15
        andq    $-4, %r15                   /* r15 = n & ~3 */

/* ------------------------------------------------------------------ *
 * step 1:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
        xorl    %r14d, %r14d
        movq    %rsi, %r13                  /* r13 = row i of A */
.Lrow1:
        vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
        vbroadcastsd (%r8,%r14,8), %ymm7    /* u2[i] */
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jge     .Ltail1
.Lvec1:
        vmovupd (%rcx,%rax,8), %ymm3        /* v1[j ..] */
        vmulpd  %ymm3, %ymm2, %ymm3         /* u1*v1 */
        vmovupd (%r13,%rax,8), %ymm5        /* A[i][j ..] */
        vaddpd  %ymm3, %ymm5, %ymm5         /* A + u1*v1 */
        vmovupd (%r9,%rax,8), %ymm4         /* v2[j ..] */
        vmulpd  %ymm4, %ymm7, %ymm4         /* u2*v2 */
        vaddpd  %ymm4, %ymm5, %ymm5         /* (A + u1*v1) + u2*v2 */
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec1
.Ltail1:
        cmpq    %rdi, %rax
        jge     .Lrow1_next
        vextractf128 $0, %ymm2, %xmm6       /* u1[i] */
        vextractf128 $0, %ymm7, %xmm7       /* u2[i] */
.Ltail1_loop:
        vmovsd  (%r13,%rax,8), %xmm5        /* A */
        vmovsd  (%rcx,%rax,8), %xmm3        /* v1[j] */
        vmulsd  %xmm6, %xmm3, %xmm3         /* u1*v1 */
        vaddsd  %xmm3, %xmm5, %xmm5         /* A + u1*v1 */
        vmovsd  (%r9,%rax,8), %xmm4         /* v2[j] */
        vmulsd  %xmm7, %xmm4, %xmm4         /* u2*v2 */
        vaddsd  %xmm4, %xmm5, %xmm5         /* (A + u1*v1) + u2*v2 */
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ltail1_loop
.Lrow1_next:
        leaq    (%r13,%rdi,8), %r13         /* next row of A: + 8*n */
        incq    %r14
        cmpq    %rdi, %r14
        jl      .Lrow1

/* ------------------------------------------------------------------ *
 * step 2:  x[i] += beta * A[j][i] * y[j]   (uses the updated A)
 * ------------------------------------------------------------------ */
        vbroadcastsd %xmm1, %ymm5           /* beta in all 4 lanes */
        xorl    %r14d, %r14d
        movq    %rsi, %r13
.Lrow2:
        vmovsd  (%rbx,%r14,8), %xmm6        /* y[r] */
        vbroadcastsd %xmm6, %ymm2           /* y[r] in all 4 lanes */
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jge     .Ltail2
.Lvec2:
        vmovupd (%r13,%rax,8), %ymm3        /* A[r][c ..] */
        vmulpd  %ymm5, %ymm3, %ymm3         /* beta*A */
        vmulpd  %ymm2, %ymm3, %ymm3         /* (beta*A)*y */
        vmovupd (%r11,%rax,8), %ymm4        /* x[c ..] */
        vaddpd  %ymm3, %ymm4, %ymm4         /* x + (beta*A)*y */
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec2
.Ltail2:
        cmpq    %rdi, %rax
        jge     .Lrow2_next
        vextractf128 $0, %ymm2, %xmm2       /* y[r] */
.Ltail2_loop:
        vmovsd  (%r13,%rax,8), %xmm3        /* A[r][c] */
        vmulsd  %xmm1, %xmm3, %xmm3         /* beta*A */
        vmulsd  %xmm2, %xmm3, %xmm3         /* (beta*A)*y */
        vaddsd  (%r11,%rax,8), %xmm3, %xmm4 /* x + ... */
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ltail2_loop
.Lrow2_next:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jl      .Lrow2

/* ------------------------------------------------------------------ *
 * step 3:  x[c] += z[c]
 * ------------------------------------------------------------------ */
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jge     .Ltail3
.Lvec3:
        vmovupd (%r11,%rax,8), %ymm3
        vmovupd (%r12,%rax,8), %ymm4
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec3
.Ltail3:
        cmpq    %rdi, %rax
        jge     .Lstep4
.Ltail3_loop:
        vmovsd  (%r11,%rax,8), %xmm3
        vaddsd  (%r12,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ltail3_loop

/* ------------------------------------------------------------------ *
 * step 4:  w[i] += alpha * dot(A[i], x)      (x is final here)
 * ------------------------------------------------------------------ */
.Lstep4:
        leaq    -4(%r15), %rcx              /* 8-wide part: run while rax < rcx */
        xorl    %r14d, %r14d
        movq    %rsi, %r13
.Lrow4:
        vxorpd  %ymm4, %ymm4, %ymm4         /* accumulator 0 */
        vxorpd  %ymm5, %ymm5, %ymm5         /* accumulator 1 */
        xorl    %eax, %eax
        cmpq    %rcx, %rax
        jge     .Ldot4
.Ldot8:
        vmovupd (%r13,%rax,8), %ymm2
        vmovupd (%r11,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%r13,%rax,8), %ymm2
        vmovupd 32(%r11,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $8, %rax
        cmpq    %rcx, %rax
        jl      .Ldot8
.Ldot4:
        cmpq    %r15, %rax
        jge     .Ldot_reduce
        vmovupd (%r13,%rax,8), %ymm2
        vmovupd (%r11,%rax,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $4, %rax
.Ldot_reduce:
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm4, %xmm5, %xmm5         /* 4 -> 2 partial sums */
        vunpckhpd %xmm5, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5         /* dot in xmm5[0] */
.Ldot_tail:
        cmpq    %rdi, %rax
        jge     .Lrow4_finish
.Ldot_tail_loop:                            /* scalar tail of the row */
        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  (%r11,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ldot_tail_loop
.Lrow4_finish:
        vmulsd  %xmm0, %xmm5, %xmm5         /* alpha * dot */
        vaddsd  (%r10,%r14,8), %xmm5, %xmm4 /* w[i] + alpha*dot */
        vmovsd  %xmm4, (%r10,%r14,8)
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        incq    %r14
        cmpq    %rdi, %r14
        jl      .Lrow4

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
