/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * 3-D explicit heat stencil on the interior 1..n-2 of two n*n*n arrays
 * (last index fastest).  One time step = "B <- A + 0.125*(Di+Dj+Dk)A"
 * followed by "A <- B + 0.125*(Di+Dj+Dk)B".
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * The work is organised as 2*tsteps passes over the interior; src/dst
 * alternate between A and B, so the second pass of each step is simply the
 * same kernel with the arrays exchanged.  The innermost (k) loop is
 * vectorised with AVX2 (4 doubles) with a scalar tail; per element the
 * arithmetic is exactly (in this order)
 *      Di = (A[i+1] - 2*A[i]) + A[i-1]      (same for j, k)
 *      y  = A[i] + 0.125 * ((Di + Dj) + Dk)
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* (%rsp)=n-2, 8(%rsp)=#vector iters */

        /* save the two array pointers */
        movq    %rdx, %r14              /* r14 = src = A */
        movq    %rcx, %rbx              /* rbx = dst = B */

        /* loop trip counts */
        leaq    -2(%rsi), %rax          /* rax = n-2 */
        movq    %rax, (%rsp)            /* row / plane / line length */
        movq    %rax, %rcx
        shrq    $2, %rcx
        movq    %rcx, 8(%rsp)           /* (n-2) >> 2  vector chunks per line */

        /* byte strides: RS = 8n (a row), PS = 8*n*n (a plane) */
        movq    %rsi, %r10
        shlq    $3, %r10                /* r10 = +RS */
        movq    %r10, %r11
        negq    %r11                    /* r11 = -RS */

        imulq   %rsi, %rsi              /* n*n */
        shlq    $3, %rsi                /* PS */
        movq    %rsi, %r12              /* r12 = +PS */
        movq    %rsi, %r13
        negq    %r13                    /* r13 = -PS */

        /* one pass writes one array from the other; 2 of them per time step */
        leaq    (%rdi,%rdi), %r15       /* r15 = 2*tsteps */

        vmovupd .LC0(%rip), %ymm13      /* 0.125,0.125,0.125,0.125 */

        .p2align 4
.Lpass:
        testq   %r15, %r15
        jz      .Lexit

        movq    (%rsp), %rdi            /* i count = n-2 */
        leaq    8(%r14,%r12), %r8       /* src + PS + 8 */
        addq    %r10, %r8               /*      + RS  --> element (1,1,1) */
        leaq    8(%rbx,%r12), %r9
        addq    %r10, %r9

        .p2align 4
.Li:
        movq    (%rsp), %rsi            /* j count = n-2 */

        .p2align 4
.Lj:
        movq    %r8, %rax               /* running src pointer for this row */
        movq    %r9, %rdx               /* running dst pointer for this row */

        movq    8(%rsp), %rcx           /* vector chunks */
        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lvec:
        vmovupd (%rax), %ymm0           /* c       = A[i][j][k..k+3]   */
        vmovupd 8(%rax), %ymm1          /* k+1 */
        vmovupd -8(%rax), %ymm2         /* k-1 */
        vmovupd (%rax,%r10), %ymm3      /* j+1 */
        vmovupd (%rax,%r11), %ymm4      /* j-1 */
        vmovupd (%rax,%r12), %ymm5      /* i+1 */
        vmovupd (%rax,%r13), %ymm6      /* i-1 */

        vaddpd  %ymm0, %ymm0, %ymm7     /* 2*c */
        vsubpd  %ymm7, %ymm5, %ymm8     /* (i+1) - 2c */
        vaddpd  %ymm6, %ymm8, %ymm8     /* Di */
        vsubpd  %ymm7, %ymm3, %ymm9     /* (j+1) - 2c */
        vaddpd  %ymm4, %ymm9, %ymm9     /* Dj */
        vsubpd  %ymm7, %ymm1, %ymm10    /* (k+1) - 2c */
        vaddpd  %ymm2, %ymm10, %ymm10   /* Dk */
        vaddpd  %ymm9, %ymm8, %ymm11    /* Di + Dj */
        vaddpd  %ymm10, %ymm11, %ymm11  /* + Dk */
        vmulpd  %ymm13, %ymm11, %ymm11  /* 0.125 * sum */
        vaddpd  %ymm0, %ymm11, %ymm11   /* + c */
        vmovupd %ymm11, (%rdx)

        addq    $32, %rax
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

.Ltail:                                 /* 0..3 remaining elements of the row */
        movq    (%rsp), %rcx
        andq    $3, %rcx
        jz      .Lrow

        .p2align 4
.Lsc:
        vmovsd  (%rax), %xmm0
        vmovsd  8(%rax), %xmm1
        vmovsd  -8(%rax), %xmm2
        vmovsd  (%rax,%r10), %xmm3
        vmovsd  (%rax,%r11), %xmm4
        vmovsd  (%rax,%r12), %xmm5
        vmovsd  (%rax,%r13), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7     /* 2*c */
        vsubsd  %xmm7, %xmm5, %xmm8
        vaddsd  %xmm6, %xmm8, %xmm8     /* Di */
        vsubsd  %xmm7, %xmm3, %xmm9
        vaddsd  %xmm4, %xmm9, %xmm9     /* Dj */
        vsubsd  %xmm7, %xmm1, %xmm10
        vaddsd  %xmm2, %xmm10, %xmm10   /* Dk */
        vaddsd  %xmm9, %xmm8, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vmulsd  %xmm13, %xmm11, %xmm11
        vaddsd  %xmm0, %xmm11, %xmm11
        vmovsd  %xmm11, (%rdx)

        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lsc

.Lrow:                                  /* next j */
        addq    %r10, %r8
        addq    %r10, %r9
        decq    %rsi
        jnz     .Lj

        /* r8/r9 now point at j = n-1 of this plane; +2*RS lands on j = 1 of
           the next plane:  PS - (n-2)*RS = 2*RS */
        leaq    (%r8,%r10,2), %r8
        leaq    (%r9,%r10,2), %r9
        decq    %rdi
        jnz     .Li

        xchgq   %r14, %rbx              /* swap src and dst for the next pass */
        decq    %r15
        jnz     .Lpass

.Lexit:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  32
.LC0:
        .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125
