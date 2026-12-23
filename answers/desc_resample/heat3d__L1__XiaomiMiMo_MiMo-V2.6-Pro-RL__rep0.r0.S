/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V ABI, GNU assembler (AT&T), AVX (VEX.256) only.
 *
 * Storage: A[i][j][k] lives at A[((i*n + j)*n + k)], k is contiguous.
 * One "pass" writes one array from the other; every time step needs two
 * passes (A -> B, then B -> A), so the whole computation is 2*tsteps passes.
 * Registers used (15): rax,rbx,rcx,rdx,rsi,rdi,rbp,r8..r15.
 */

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d,@function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    leaq    (%rdi,%rdi), %rax           /* 2*tsteps */
    movq    %rax, 40(%rsp)              /* pass counter               */
    movq    %rdx, 0(%rsp)               /* src = A                    */
    movq    %rcx, 8(%rsp)               /* dst = B                    */

    leaq    (,%rsi,8), %r12             /* r12 = 8n     (j stride)    */
    imulq   %rsi, %r12, %r13            /* r13 = 8n^2   (i stride)    */
    leaq    -2(%rsi), %rax              /* rax = n-2                  */
    movq    %rax, 16(%rsp)              /* count = n-2                */
    movq    %rax, %rcx
    shrq    $2, %rcx
    movq    %rcx, 24(%rsp)              /* count>>2 : 4-wide chunks   */
    andq    $3, %rax
    movq    %rax, 32(%rsp)              /* count&3  : scalar tail     */

.Lpass:
    vmovupd .Lc0125(%rip), %ymm14       /* 0.125 * 4                  */
    vmovupd .Lc2(%rip), %ymm15          /* 2.0   * 4                  */

    movq    8(%rsp), %r14
    subq    0(%rsp), %r14               /* delta = dst - src          */
    movq    0(%rsp), %rax
    addq    %r13, %rax                  /* p_i = src + 8n^2   (i = 1) */
    movq    16(%rsp), %r15              /* i counter = count          */

.Li:
    leaq    (%rax,%r12), %rbx           /* X = p_i + 8n       (j = 1) */
    movq    16(%rsp), %rcx              /* j counter = count          */

.Lj:
    leaq    (%rbx,%r12), %r8            /* j+1                        */
    movq    %rbx, %r9
    subq    %r12, %r9                   /* j-1                        */
    leaq    (%rbx,%r13), %r10           /* i+1                        */
    movq    %rbx, %r11
    subq    %r13, %r11                  /* i-1                        */
    leaq    (%rbx,%r14), %rbp           /* matching dst element       */

    movq    $1, %rdx                    /* k = 1                      */
    movq    24(%rsp), %rdi              /* # of 4-wide chunks         */
    movq    32(%rsp), %rsi              /* # of leftover scalars      */

    testq   %rdi, %rdi
    jz      .Ltail

    /* ---- vector k loop: 4 points per iteration ---- */
.Lkvec:
    vmovupd      (%rbx,%rdx,8), %ymm0   /* c(k..k+3)                  */
    vmovupd      8(%rbx,%rdx,8), %ymm1  /* c(k+1..)                   */
    vmovupd     -8(%rbx,%rdx,8), %ymm2  /* c(k-1..)                   */
    vmovupd      (%r8,%rdx,8), %ymm3    /* c (j+1)                    */
    vmovupd      (%r9,%rdx,8), %ymm4    /* c (j-1)                    */
    vmovupd     (%r10,%rdx,8), %ymm5    /* c (i+1)                    */
    vmovupd     (%r11,%rdx,8), %ymm6    /* c (i-1)                    */

    vmulpd  %ymm15, %ymm0, %ymm8        /* 2*c                        */
    vsubpd  %ymm8, %ymm5, %ymm9         /* c(i+1) - 2c                */
    vaddpd  %ymm6, %ymm9, %ymm9         /*          + c(i-1)          */
    vmulpd  %ymm14, %ymm9, %ymm9        /* * 0.125                    */
    vaddpd  %ymm0, %ymm9, %ymm7         /* c + term_i                 */

    vsubpd  %ymm8, %ymm3, %ymm9         /* c(j+1) - 2c                */
    vaddpd  %ymm4, %ymm9, %ymm9         /*          + c(j-1)          */
    vmulpd  %ymm14, %ymm9, %ymm9
    vaddpd  %ymm7, %ymm9, %ymm7         /* + term_j                   */

    vsubpd  %ymm8, %ymm1, %ymm9         /* c(k+1) - 2c                */
    vaddpd  %ymm2, %ymm9, %ymm9         /*          + c(k-1)          */
    vmulpd  %ymm14, %ymm9, %ymm9
    vaddpd  %ymm7, %ymm9, %ymm7         /* + term_k                   */

    vmovupd %ymm7, (%rbp,%rdx,8)
    addq    $4, %rdx
    decq    %rdi
    jnz     .Lkvec

    /* ---- scalar tail: at most 3 points ---- */
.Ltail:
    testq   %rsi, %rsi
    jz      .Ljnext

.Lksc:
    vmovsd       (%rbx,%rdx,8), %xmm0
    vmovsd       8(%rbx,%rdx,8), %xmm1
    vmovsd      -8(%rbx,%rdx,8), %xmm2
    vmovsd       (%r8,%rdx,8), %xmm3
    vmovsd       (%r9,%rdx,8), %xmm4
    vmovsd      (%r10,%rdx,8), %xmm5
    vmovsd      (%r11,%rdx,8), %xmm6

    vmulsd  %xmm15, %xmm0, %xmm8
    vsubsd  %xmm8, %xmm5, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm0, %xmm9, %xmm7

    vsubsd  %xmm8, %xmm3, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm7, %xmm9, %xmm7

    vsubsd  %xmm8, %xmm1, %xmm9
    vaddsd  %xmm2, %xmm9, %xmm9
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm7, %xmm9, %xmm7

    vmovsd  %xmm7, (%rbp,%rdx,8)
    incq    %rdx
    decq    %rsi
    jnz     .Lksc

.Ljnext:
    addq    %r12, %rbx                  /* next j row                 */
    decq    %rcx
    jnz     .Lj

    addq    %r13, %rax                  /* next i plane               */
    decq    %r15
    jnz     .Li

    /* swap src and dst for the next pass */
    movq    0(%rsp), %rax
    movq    8(%rsp), %rcx
    movq    %rcx, 0(%rsp)
    movq    %rax, 8(%rsp)
    decq    40(%rsp)
    jnz     .Lpass

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 32
.Lc0125:
    .double 0.125, 0.125, 0.125, 0.125
.Lc2:
    .double 2.0, 2.0, 2.0, 2.0
