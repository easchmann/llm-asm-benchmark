/* heat3d: 3-D explicit heat-equation stencil (Polybench-style)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   for t = 1..tsteps:
 *       B = A + 0.125*(Di A + Dj A + Dk A)   (interior only)
 *       A = B + 0.125*(Di B + Dj B + Dk B)   (interior only)
 *
 * System V AMD64 ABI, AT&T syntax, AVX/AVX2 (no AVX-512, no FMA so that the
 * rounding matches a plain mul+add reference).
 */

        .section .rodata
        .align 8
.LC_eighth:
        .quad   0x3fc0000000000000      /* 0.125 */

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
        subq    $32, %rsp

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdx, %r8               /* src = A */
        movq    %rcx, %r9               /* dst = B */

        movq    %rsi, %rbx
        subq    $2, %rbx                /* count = n-2 (interior length) */
        jle     .Ldone                  /* nothing to do (n < 3) */

        testq   %rdi, %rdi
        jle     .Ldone
        leaq    (%rdi,%rdi), %rdi       /* passes = 2*tsteps */

        movq    %rsi, %r10
        shlq    $3, %r10                /* stride_j = n*8 bytes */
        movq    %r10, %r11
        imulq   %rsi, %r11              /* stride_i = n*n*8 bytes */

        /* base offset of element (1,1,1) in bytes */
        leaq    8(%r10,%r11), %rax
        movq    %rax, 0(%rsp)

        /* delta_i = stride_i - (n-2)*stride_j */
        movq    %rbx, %rax
        imulq   %r10, %rax
        negq    %rax
        addq    %r11, %rax
        movq    %rax, 8(%rsp)

        /* negative strides */
        movq    %r10, %rcx
        negq    %rcx                    /* -stride_j */
        movq    %r11, %rbp
        negq    %rbp                    /* -stride_i */

        vbroadcastsd .LC_eighth(%rip), %ymm13

/* ---------------------------------------------------------------- */
.Lpass:
        movq    0(%rsp), %rax
        leaq    (%r8,%rax), %rsi        /* rowA = src + boff */
        leaq    (%r9,%rax), %rdx        /* rowB = dst + boff */
        movq    %rbx, %r12              /* i counter */

.Li_loop:
        movq    %rbx, %r13              /* j counter */

.Lj_loop:
        movq    %rsi, %r14              /* pA */
        movq    %rdx, %r15              /* pB */
        movq    %rbx, %rax              /* k counter */

        cmpq    $8, %rax
        jb      .Lk4_check

/* -------- main vector loop: 8 doubles per iteration -------- */
        .align 16
.Lk8:
        vmovupd (%r14), %ymm0
        vmovupd 32(%r14), %ymm5
        vaddpd  %ymm0, %ymm0, %ymm1             /* 2*c */
        vaddpd  %ymm5, %ymm5, %ymm6

        vmovupd (%r14,%r11), %ymm2              /* i+1 */
        vmovupd 32(%r14,%r11), %ymm7
        vsubpd  %ymm1, %ymm2, %ymm2
        vsubpd  %ymm6, %ymm7, %ymm7
        vaddpd  (%r14,%rbp), %ymm2, %ymm2       /* + i-1  -> di */
        vaddpd  32(%r14,%rbp), %ymm7, %ymm7

        vmovupd (%r14,%r10), %ymm3              /* j+1 */
        vmovupd 32(%r14,%r10), %ymm8
        vsubpd  %ymm1, %ymm3, %ymm3
        vsubpd  %ymm6, %ymm8, %ymm8
        vaddpd  (%r14,%rcx), %ymm3, %ymm3       /* + j-1  -> dj */
        vaddpd  32(%r14,%rcx), %ymm8, %ymm8

        vmovupd 8(%r14), %ymm4                  /* k+1 */
        vmovupd 40(%r14), %ymm9
        vsubpd  %ymm1, %ymm4, %ymm4
        vsubpd  %ymm6, %ymm9, %ymm9
        vaddpd  -8(%r14), %ymm4, %ymm4          /* + k-1  -> dk */
        vaddpd  24(%r14), %ymm9, %ymm9

        vaddpd  %ymm3, %ymm2, %ymm2             /* di+dj */
        vaddpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm2, %ymm2             /* +dk */
        vaddpd  %ymm9, %ymm7, %ymm7
        vmulpd  %ymm13, %ymm2, %ymm2            /* *0.125 (exact scaling) */
        vmulpd  %ymm13, %ymm7, %ymm7
        vaddpd  %ymm0, %ymm2, %ymm2             /* + c */
        vaddpd  %ymm5, %ymm7, %ymm7

        vmovupd %ymm2, (%r15)
        vmovupd %ymm7, 32(%r15)

        addq    $64, %r14
        addq    $64, %r15
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lk8

.Lk4_check:
        cmpq    $4, %rax
        jb      .Lktail

/* -------- one 4-wide vector block -------- */
        vmovupd (%r14), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1
        vmovupd (%r14,%r11), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r14,%rbp), %ymm2, %ymm2
        vmovupd (%r14,%r10), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r14,%rcx), %ymm3, %ymm3
        vmovupd 8(%r14), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%r14), %ymm4, %ymm4
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%r15)

        addq    $32, %r14
        addq    $32, %r15
        subq    $4, %rax

.Lktail:
        testq   %rax, %rax
        jz      .Lj_next

/* -------- scalar remainder -------- */
        .align 16
.Lk_scalar:
        vmovsd  (%r14), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%r14,%r11), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r14,%rbp), %xmm2, %xmm2
        vmovsd  (%r14,%r10), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r14,%rcx), %xmm3, %xmm3
        vmovsd  8(%r14), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%r14), %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm13, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15)

        addq    $8, %r14
        addq    $8, %r15
        decq    %rax
        jnz     .Lk_scalar

.Lj_next:
        addq    %r10, %rsi
        addq    %r10, %rdx
        decq    %r13
        jnz     .Lj_loop

        addq    8(%rsp), %rsi           /* next i row base */
        addq    8(%rsp), %rdx
        decq    %r12
        jnz     .Li_loop

        xchgq   %r8, %r9                /* swap src/dst for next half-step */
        decq    %rdi
        jnz     .Lpass

        vzeroupper
.Ldone:
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
