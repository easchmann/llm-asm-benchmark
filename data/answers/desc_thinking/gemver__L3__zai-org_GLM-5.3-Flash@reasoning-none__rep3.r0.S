/*
 * gemver -- PolyBench-style kernel for x86-64 Linux (System V ABI),
 * GNU assembler, AT&T syntax.
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * Row-major A (n x n): A[i][j] = A[i*n + j].  n >= 1, no aliasing.
 *
 * Computation (kept bit-for-bit identical to the scalar C loop order,
 * no FMA is used so every multiply/add rounds exactly like the C code):
 *   1) for i,j:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) for i,j:  x[i]    += beta * A[j][i] * y[j]
 *   3) for i:    x[i]    += z[i]
 *   4) for i,j:  w[i]    += alpha * A[i][j] * x[j]
 *
 * System V argument locations:
 *   n=%rdi  alpha=%xmm0  beta=%xmm1  A=%rsi  u1=%rdx  v1=%rcx
 *   u2=%r8  v2=%r9  w=8(%rsp)  x=16(%rsp)  y=24(%rsp)  z=32(%rsp)
 *
 * Internal conventions:
 *   r10=n  r11=A  rbx=w  r12=x  r13=y  r14=z
 *   rsi=n-4  rdi=n-2 (4-lane / 2-lane loop limits)
 *   xmm4=alpha  xmm5=beta, everything else is scratch.
 *
 * Uses only AVX/AVX2 (256-bit) vector instructions, no AVX-512.
 * Leaf function: contains no calls.
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* stack arguments (offsets shifted by the six pushes above) */
        mov     56(%rsp), %rbx          /* w */
        mov     64(%rsp), %r12          /* x */
        mov     72(%rsp), %r13          /* y */
        mov     80(%rsp), %r14          /* z */

        vmovapd %xmm0, %xmm4            /* keep alpha */
        vmovapd %xmm1, %xmm5            /* keep beta  */
        mov     %rdi, %r10              /* n */
        mov     %rsi, %r11              /* A */
        lea     -4(%r10), %rsi          /* n - 4 */
        lea     -2(%r10), %rdi          /* n - 2 */

/* -------------------------------------------------------------------------
 * Part 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------------- */
        xor     %r15d, %r15d            /* i = 0 */
        mov     %r11, %rbp              /* rbp = &A[i][0], current row */
.Lp1_row:
        cmp     %r10, %r15
        jge     .Lp1_done
        vbroadcastsd    (%rdx,%r15,8), %ymm0    /* u1[i] to 4 lanes */
        vbroadcastsd    (%r8,%r15,8), %ymm1     /* u2[i] to 4 lanes */
        xor     %eax, %eax              /* j = 0 */
.Lp1_j4:
        cmp     %rsi, %rax              /* while (j <= n-4) */
        jg      .Lp1_j2
        vmovupd (%rcx,%rax,8), %ymm2            /* v1[j..j+3] */
        vmulpd  %ymm0, %ymm2, %ymm2             /* u1[i]*v1[j..] */
        vmovupd (%r9,%rax,8), %ymm3             /* v2[j..j+3] */
        vmulpd  %ymm1, %ymm3, %ymm3             /* u2[i]*v2[j..] */
        vaddpd  %ymm3, %ymm2, %ymm2             /* u1[i]*v1[j] + u2[i]*v2[j] */
        vaddpd  %ymm2, (%rbp,%rax,8), %ymm3     /* + A[i][j..j+3] */
        vmovupd %ymm3, (%rbp,%rax,8)
        add     $4, %rax
        jmp     .Lp1_j4
.Lp1_j2:
        cmp     %rdi, %rax              /* maybe 2 elements left */
        jg      .Lp1_j1
        vmovupd (%rcx,%rax,8), %xmm2
        vmulpd  %xmm0, %xmm2, %xmm2
        vmovupd (%r9,%rax,8), %xmm3
        vmulpd  %xmm1, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, (%rbp,%rax,8), %xmm3
        vmovupd %xmm3, (%rbp,%rax,8)
        add     $2, %rax
.Lp1_j1:
        cmp     %r10, %rax              /* maybe 1 element left */
        jge     .Lp1_next
        vmulsd  (%rcx,%rax,8), %xmm0, %xmm2     /* u1[i]*v1[j] */
        vmulsd  (%r9,%rax,8), %xmm1, %xmm3      /* u2[i]*v2[j] */
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, (%rbp,%rax,8), %xmm2     /* + A[i][j] */
        vmovsd  %xmm2, (%rbp,%rax,8)
.Lp1_next:
        add     $1, %r15                        /* i++ */
        mov     %r10, %rax
        shl     $3, %rax
        add     %rax, %rbp                      /* advance row by n*8 bytes */
        jmp     .Lp1_row
.Lp1_done:

/* -------------------------------------------------------------------------
 * Part 2:  x[i] += beta * A[j][i] * y[j]
 * Iterate over rows j of A; for a fixed i the terms are still added in
 * increasing j, and each term is computed as ((beta*A[j][i])*y[j]),
 * exactly matching the reference accumulation/rounding order.
 * ------------------------------------------------------------------------- */
        vbroadcastsd    %xmm5, %ymm6            /* beta in all lanes */
        mov     %r11, %rbp                      /* rbp = &A[j][0] */
        lea     (%r13,%r10,8), %rdx             /* one-past-end of y */
.Lp2_row:
        cmp     %r13, %rdx
        je      .Lp2_done
        vbroadcastsd    (%r13), %ymm7           /* y[j] to 4 lanes */
        xor     %eax, %eax                      /* i = 0 */
.Lp2_j4:
        cmp     %rsi, %rax
        jg      .Lp2_j2
        vmulpd  %ymm6, (%rbp,%rax,8), %ymm2     /* beta * A[j][i..i+3] */
        vmulpd  %ymm7, %ymm2, %ymm2             /* ... * y[j] */
        vaddpd  %ymm2, (%r12,%rax,8), %ymm3     /* x[i..i+3] += ... */
        vmovupd %ymm3, (%r12,%rax,8)
        add     $4, %rax
        jmp     .Lp2_j4
.Lp2_j2:
        cmp     %rdi, %rax
        jg      .Lp2_j1
        vmulpd  %xmm6, (%rbp,%rax,8), %xmm2
        vmulpd  %xmm7, %xmm2, %xmm2
        vaddpd  %xmm2, (%r12,%rax,8), %xmm3
        vmovupd %xmm3, (%r12,%rax,8)
        add     $2, %rax
.Lp2_j1:
        cmp     %r10, %rax
        jge     .Lp2_next
        vmulsd  (%rbp,%rax,8), %xmm5, %xmm2     /* beta * A[j][i] */
        vmulsd  (%r13), %xmm2, %xmm2            /* ... * y[j] */
        vaddsd  (%r12,%rax,8), %xmm2, %xmm2     /* x[i] += ... */
        vmovsd  %xmm2, (%r12,%rax,8)
.Lp2_next:
        mov     %r10, %rax
        shl     $3, %rax
        add     %rax, %rbp                      /* next row of A */
        add     $8, %r13                        /* next y[j] */
        jmp     .Lp2_row
.Lp2_done:

/* -------------------------------------------------------------------------
 * Part 3:  x[i] += z[i]
 * ------------------------------------------------------------------------- */
        xor     %eax, %eax
.Lp3_j4:
        cmp     %rsi, %rax
        jg      .Lp3_j2
        vmovupd (%r14,%rax,8), %ymm2            /* z[i..i+3] */
        vaddpd  %ymm2, (%r12,%rax,8), %ymm3     /* x[i..i+3] += z */
        vmovupd %ymm3, (%r12,%rax,8)
        add     $4, %rax
        jmp     .Lp3_j4
.Lp3_j2:
        cmp     %rdi, %rax
        jg      .Lp3_j1
        vmovupd (%r14,%rax,8), %xmm2
        vaddpd  %xmm2, (%r12,%rax,8), %xmm3
        vmovupd %xmm3, (%r12,%rax,8)
        add     $2, %rax
.Lp3_j1:
        cmp     %r10, %rax
        jge     .Lp3_done
        vmovsd  (%r14,%rax,8), %xmm2
        vaddsd  %xmm2, (%r12,%rax,8), %xmm2     /* x[i] + z[i] */
        vmovsd  %xmm2, (%r12,%rax,8)
.Lp3_done:

/* -------------------------------------------------------------------------
 * Part 4:  w[i] += alpha * A[i][j] * x[j]
 * Each w[i] is a serial dependency chain (one add per term, in order of j),
 * so the inner loop is kept scalar to reproduce the reference rounding
 * exactly; terms are computed as ((alpha*A[i][j])*x[j]).
 * ------------------------------------------------------------------------- */
        mov     %r11, %rbp              /* rbp = &A[i][0] */
        xor     %r15d, %r15d            /* i = 0 */
.Lp4_row:
        cmp     %r10, %r15
        jge     .Lp4_done
        vmovsd  (%rbx,%r15,8), %xmm2    /* acc = current w[i] */
        xor     %eax, %eax              /* j = 0 */
.Lp4_j:
        cmp     %r10, %rax
        jge     .Lp4_store
        vmulsd  (%rbp,%rax,8), %xmm4, %xmm3     /* alpha * A[i][j] */
        vmulsd  (%r12,%rax,8), %xmm3, %xmm3     /* ... * x[j] */
        vaddsd  %xmm3, %xmm2, %xmm2             /* acc += term */
        add     $1, %rax
        jmp     .Lp4_j
.Lp4_store:
        vmovsd  %xmm2, (%rbx,%r15,8)    /* w[i] = acc */
        mov     %r10, %rax
        shl     $3, %rax
        add     %rax, %rbp              /* next row of A */
        add     $1, %r15                /* i++ */
        jmp     .Lp4_row
.Lp4_done:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
