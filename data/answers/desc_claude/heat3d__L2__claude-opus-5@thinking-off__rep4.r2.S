/* heat3d: 3-D explicit heat-equation stencil, AVX, AT&T syntax.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Per time step:
 *   B[i][j][k] = A[i][j][k]
 *              + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *              + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *              + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *   then the same update from B back into A.
 * for 1 <= i,j,k <= n-2.  Boundaries untouched.
 *
 * Terms are accumulated in the same left-to-right order as the natural
 * C expression so the floating-point result matches a plain scalar
 * implementation exactly (no FMA contraction is used).
 *
 * Spill slots live BELOW the pushed callee-saved registers (indexed from
 * %rsp) so they cannot alias the saved register images.
 *   0(%rsp)  = tsteps counter
 *   8(%rsp)  = A
 *  16(%rsp)  = B
 *  24(%rsp)  = n
 *  32(%rsp)  = (nk & ~3) * 8   vector trip byte count
 *  40(%rsp)  = nk * 8          total byte count
 *  48(%rsp)  = n-2             i upper bound
 *  56(%rsp)  = in row (i,j-1)
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /* rdi=tsteps  rsi=n  rdx=A  rcx=B */
        cmpq    $3, %rsi
        jl      .Lepi
        testq   %rdi, %rdi
        jle     .Lepi

        movq    %rdi, 0(%rsp)           /* tsteps */
        movq    %rdx, 8(%rsp)           /* A */
        movq    %rcx, 16(%rsp)          /* B */
        movq    %rsi, 24(%rsp)          /* n */

        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = n*8      (j stride, bytes) */
        movq    %r13, %r14
        imulq   %rsi, %r14              /* r14 = n*n*8    (i stride, bytes) */

        movq    %rsi, %r15
        subq    $2, %r15                /* r15 = nk = n-2 */

        movq    %r15, %rax
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rax, 32(%rsp)          /* (nk & ~3)*8 */

        movq    %r15, %rax
        shlq    $3, %rax
        movq    %rax, 40(%rsp)          /* nk*8 */

        movq    %r15, %rax
        movq    %rax, 48(%rsp)          /* i upper bound = n-2 */

        vbroadcastsd    .LCeighth(%rip), %ymm13   /* 0.125 */
        vbroadcastsd    .LCtwo(%rip), %ymm14      /* 2.0   */

.Ltstep:
        /* ---- A -> B ---- */
        movq    8(%rsp), %r8
        movq    16(%rsp), %r9
        leaq    .Lret1(%rip), %r12
        jmp     .Lsweep
.Lret1:
        /* ---- B -> A ---- */
        movq    16(%rsp), %r8
        movq    8(%rsp), %r9
        leaq    .Lret2(%rip), %r12
        jmp     .Lsweep
.Lret2:
        movq    0(%rsp), %rax
        decq    %rax
        movq    %rax, 0(%rsp)
        jg      .Ltstep

.Lepi:
        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

/* -----------------------------------------------------------------
 * sweep: read from %r8, write to %r9.  Returns by jumping to *%r12.
 *
 * Live across the sweep:
 *   r8  = in base pointer
 *   r9  = out base pointer
 *   r12 = return address
 *   r13 = n*8      (j stride)
 *   r14 = n*n*8    (i stride)
 *   r15 = nk = n-2
 *   ymm13 = 0.125, ymm14 = 2.0
 * Scratch: rax rbx rcx rdx rsi rdi rbp r10 r11, ymm0-ymm6
 * ----------------------------------------------------------------- */
        .p2align 4
.Lsweep:
        movq    $1, %r10                /* i = 1 */

.Li_loop:
        /* row pointer for (i, j=1): base + i*(n*n*8) + 1*(n*8) */
        movq    %r10, %rax
        imulq   %r14, %rax
        addq    %r13, %rax
        leaq    (%r8,%rax), %rcx        /* in  row (i,1) */
        leaq    (%r9,%rax), %rdx        /* out row (i,1) */

        movq    %r15, %r11              /* j iterations = n-2 */

.Lj_loop:
        /* precompute neighbour row bases for this (i,j) */
        movq    %rcx, %rdi
        subq    %r14, %rdi              /* in row (i-1,j) */
        movq    %rcx, %rbp
        addq    %r14, %rbp              /* in row (i+1,j) */
        movq    %rcx, %rax
        subq    %r13, %rax              /* in row (i,j-1) */
        movq    %rax, 56(%rsp)
        leaq    (%rcx,%r13), %rbx       /* in row (i,j+1) */

        xorq    %rsi, %rsi              /* k byte offset within row */
        cmpq    $0, 32(%rsp)
        je      .Lk_scalar_pre

        .p2align 4
.Lk_vec:
        /* center value, k index starts at 1 -> byte offset 8 */
        vmovupd 8(%rcx,%rsi), %ymm0             /* c = in[i][j][k] */
        vmulpd  %ymm14, %ymm0, %ymm6            /* 2*c */

        /* ---- i direction: in[i+1] - 2c + in[i-1] ---- */
        vmovupd 8(%rbp,%rsi), %ymm1             /* i+1 */
        vsubpd  %ymm6, %ymm1, %ymm1             /* - 2c */
        vaddpd  8(%rdi,%rsi), %ymm1, %ymm1      /* + i-1 */
        vmulpd  %ymm13, %ymm1, %ymm1            /* * 0.125 */

        /* ---- j direction: in[j+1] - 2c + in[j-1] ---- */
        movq    56(%rsp), %rax
        vmovupd 8(%rbx,%rsi), %ymm2             /* j+1 */
        vsubpd  %ymm6, %ymm2, %ymm2             /* - 2c */
        vaddpd  8(%rax,%rsi), %ymm2, %ymm2      /* + j-1 */
        vmulpd  %ymm13, %ymm2, %ymm2            /* * 0.125 */

        /* ---- k direction: in[k+1] - 2c + in[k-1] ---- */
        vmovupd 16(%rcx,%rsi), %ymm3            /* k+1 */
        vsubpd  %ymm6, %ymm3, %ymm3             /* - 2c */
        vaddpd  (%rcx,%rsi), %ymm3, %ymm3       /* + k-1 */
        vmulpd  %ymm13, %ymm3, %ymm3            /* * 0.125 */

        /* out = c + ti + tj + tk  (left-to-right) */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0

        vmovupd %ymm0, 8(%rdx,%rsi)

        addq    $32, %rsi
        cmpq    32(%rsp), %rsi
        jb      .Lk_vec

.Lk_scalar_pre:
        /* remaining scalar elements: while rsi < nk*8 */
        cmpq    40(%rsp), %rsi
        jae     .Lj_next

        .p2align 4
.Lk_scalar:
        vmovsd  8(%rcx,%rsi), %xmm0             /* c */
        vmulsd  %xmm14, %xmm0, %xmm6            /* 2*c */

        vmovsd  8(%rbp,%rsi), %xmm1             /* i+1 */
        vsubsd  %xmm6, %xmm1, %xmm1
        vaddsd  8(%rdi,%rsi), %xmm1, %xmm1      /* + i-1 */
        vmulsd  %xmm13, %xmm1, %xmm1

        movq    56(%rsp), %rax
        vmovsd  8(%rbx,%rsi), %xmm2             /* j+1 */
        vsubsd  %xmm6, %xmm2, %xmm2
        vaddsd  8(%rax,%rsi), %xmm2, %xmm2      /* + j-1 */
        vmulsd  %xmm13, %xmm2, %xmm2

        vmovsd  16(%rcx,%rsi), %xmm3            /* k+1 */
        vsubsd  %xmm6, %xmm3, %xmm3
        vaddsd  (%rcx,%rsi), %xmm3, %xmm3       /* + k-1 */
        vmulsd  %xmm13, %xmm3, %xmm3

        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0

        vmovsd  %xmm0, 8(%rdx,%rsi)

        addq    $8, %rsi
        cmpq    40(%rsp), %rsi
        jb      .Lk_scalar

.Lj_next:
        addq    %r13, %rcx              /* next j row */
        addq    %r13, %rdx
        decq    %r11
        jg      .Lj_loop

        incq    %r10
        cmpq    48(%rsp), %r10
        jle     .Li_loop

        jmp     *%r12

        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LCeighth:
        .double 0.125
.LCtwo:
        .double 2.0

        .section .note.GNU-stack,"",@progbits
