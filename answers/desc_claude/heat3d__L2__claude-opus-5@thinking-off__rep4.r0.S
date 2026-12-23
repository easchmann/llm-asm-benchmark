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
 */

        .text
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
        subq    $64, %rsp

        /* rdi=tsteps  rsi=n  rdx=A  rcx=B */
        cmpq    $3, %rsi
        jl      .Lepi
        testq   %rdi, %rdi
        jle     .Lepi

        movq    %rdi, -8(%rbp)          /* tsteps */
        movq    %rdx, -16(%rbp)         /* A */
        movq    %rcx, -24(%rbp)         /* B */
        movq    %rsi, -32(%rbp)         /* n */

        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = n*8      (j stride, bytes) */
        movq    %r13, %r14
        imulq   %rsi, %r14              /* r14 = n*n*8    (i stride, bytes) */

        movq    %rsi, %r15
        subq    $2, %r15                /* r15 = nk = n-2 */
        movq    %r15, %rbx
        andq    $-4, %rbx               /* rbx = nk & ~3  (vector part) */
        movq    %rbx, -40(%rbp)
        movq    %r15, -48(%rbp)

        vbroadcastsd    .LCeighth(%rip), %ymm14
        vbroadcastsd    .LChalf(%rip), %ymm15

.Ltstep:
        /* ---- A -> B ---- */
        movq    -16(%rbp), %r8
        movq    -24(%rbp), %r9
        leaq    .Lret1(%rip), %r12
        jmp     .Lsweep
.Lret1:
        /* ---- B -> A ---- */
        movq    -24(%rbp), %r8
        movq    -16(%rbp), %r9
        leaq    .Lret2(%rip), %r12
        jmp     .Lsweep
.Lret2:
        movq    -8(%rbp), %rax
        decq    %rax
        movq    %rax, -8(%rbp)
        jg      .Ltstep

.Lepi:
        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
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
 *   -32(%rbp) = n, -40(%rbp) = nk&~3
 * Scratch: rax rbx rcx rdx rsi rdi r10 r11, ymm0-ymm6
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
        xorq    %rsi, %rsi              /* k byte offset within row */
        movq    -40(%rbp), %rbx         /* vector trip bytes count later */
        shlq    $3, %rbx                /* (nk&~3)*8 */
        testq   %rbx, %rbx
        jz      .Lk_scalar_pre

        .p2align 4
.Lk_vec:
        /* k-direction: center at 8(%rcx,%rsi) */
        vmovupd 8(%rcx,%rsi), %ymm0             /* center */
        vmovupd (%rcx,%rsi), %ymm1              /* k-1 */
        vaddpd  16(%rcx,%rsi), %ymm1, %ymm1     /* + k+1 */

        /* i-direction */
        movq    %rcx, %rax
        subq    %r14, %rax
        vmovupd 8(%rax,%rsi), %ymm2             /* i-1 */
        movq    %rcx, %rax
        addq    %r14, %rax
        vaddpd  8(%rax,%rsi), %ymm2, %ymm2      /* + i+1 */

        /* j-direction */
        movq    %rcx, %rax
        subq    %r13, %rax
        vmovupd 8(%rax,%rsi), %ymm3             /* j-1 */
        movq    %rcx, %rax
        addq    %r13, %rax
        vaddpd  8(%rax,%rsi), %ymm3, %ymm3      /* + j+1 */

        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1             /* sum of 6 neighbors */

        vmulpd  %ymm15, %ymm0, %ymm0            /* 0.5*center */
        vmulpd  %ymm14, %ymm1, %ymm1            /* 0.125*sum */
        vsubpd  %ymm0, %ymm1, %ymm1             /* result */

        vmovupd %ymm1, 8(%rdx,%rsi)

        addq    $32, %rsi
        cmpq    %rbx, %rsi
        jb      .Lk_vec

.Lk_scalar_pre:
        /* remaining scalar elements: while (rsi/8) < nk */
        movq    %r15, %rbx
        shlq    $3, %rbx                /* nk*8 */
        cmpq    %rbx, %rsi
        jae     .Lj_next

        .p2align 4
.Lk_scalar:
        vmovsd  8(%rcx,%rsi), %xmm0             /* center */
        vmovsd  (%rcx,%rsi), %xmm1              /* k-1 */
        vaddsd  16(%rcx,%rsi), %xmm1, %xmm1     /* + k+1 */

        movq    %rcx, %rax
        subq    %r14, %rax
        vmovsd  8(%rax,%rsi), %xmm2
        movq    %rcx, %rax
        addq    %r14, %rax
        vaddsd  8(%rax,%rsi), %xmm2, %xmm2

        movq    %rcx, %rax
        subq    %r13, %rax
        vmovsd  8(%rax,%rsi), %xmm3
        movq    %rcx, %rax
        addq    %r13, %rax
        vaddsd  8(%rax,%rsi), %xmm3, %xmm3

        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1

        vmulsd  %xmm15, %xmm0, %xmm0
        vmulsd  %xmm14, %xmm1, %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1

        vmovsd  %xmm1, 8(%rdx,%rsi)

        addq    $8, %rsi
        cmpq    %rbx, %rsi
        jb      .Lk_scalar

.Lj_next:
        addq    %r13, %rcx              /* next j row */
        addq    %r13, %rdx
        decq    %r11
        jg      .Lj_loop

        incq    %r10
        movq    -32(%rbp), %rax
        subq    $2, %rax                /* n-2 */
        cmpq    %rax, %r10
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
