/* heat3d: 3-D explicit heat-equation stencil, AVX/AVX2, AT&T syntax.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Per time step:
 *   B[i][j][k] = A[i][j][k] + 0.125*(D_i A + D_j A + D_k A)
 *   A[i][j][k] = B[i][j][k] + 0.125*(D_i B + D_j B + D_k B)
 * for 1 <= i,j,k <= n-2.  Boundaries untouched.
 *
 * Expanded point formula:
 *   out = 0.125*(in[i-1]+in[i+1]+in[j-1]+in[j+1]+in[k-1]+in[k+1])
 *         - 0.5*in[i][j][k]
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
 *  56(%rsp)  = scratch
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

        vbroadcastsd    .LCeighth(%rip), %ymm14
        vbroadcastsd    .LChalf(%rip), %ymm15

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
 *   ymm14 = 0.125, ymm15 = 0.5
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
        /* k-direction: center at 8(%rcx,%rsi) */
        vmovupd 8(%rcx,%rsi), %ymm0             /* center */
        vmovupd (%rcx,%rsi), %ymm1              /* k-1 */
        vaddpd  16(%rcx,%rsi), %ymm1, %ymm1     /* + k+1 */

        /* i-direction */
        vmovupd 8(%rdi,%rsi), %ymm2             /* i-1 */
        vaddpd  8(%rbp,%rsi), %ymm2, %ymm2      /* + i+1 */

        /* j-direction */
        movq    56(%rsp), %rax
        vmovupd 8(%rax,%rsi), %ymm3             /* j-1 */
        vaddpd  8(%rbx,%rsi), %ymm3, %ymm3      /* + j+1 */

        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1             /* sum of 6 neighbors */

        vmulpd  %ymm15, %ymm0, %ymm0            /* 0.5*center */
        vmulpd  %ymm14, %ymm1, %ymm1            /* 0.125*sum */
        vsubpd  %ymm0, %ymm1, %ymm1             /* result */

        vmovupd %ymm1, 8(%rdx,%rsi)

        addq    $32, %rsi
        cmpq    32(%rsp), %rsi
        jb      .Lk_vec

.Lk_scalar_pre:
        /* remaining scalar elements: while rsi < nk*8 */
        cmpq    40(%rsp), %rsi
        jae     .Lj_next

        .p2align 4
.Lk_scalar:
        vmovsd  8(%rcx,%rsi), %xmm0             /* center */
        vmovsd  (%rcx,%rsi), %xmm1              /* k-1 */
        vaddsd  16(%rcx,%rsi), %xmm1, %xmm1     /* + k+1 */

        vmovsd  8(%rdi,%rsi), %xmm2
        vaddsd  8(%rbp,%rsi), %xmm2, %xmm2

        movq    56(%rsp), %rax
        vmovsd  8(%rax,%rsi), %xmm3
        vaddsd  8(%rbx,%rsi), %xmm3, %xmm3

        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1

        vmulsd  %xmm15, %xmm0, %xmm0
        vmulsd  %xmm14, %xmm1, %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1

        vmovsd  %xmm1, 8(%rdx,%rsi)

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
.LChalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
