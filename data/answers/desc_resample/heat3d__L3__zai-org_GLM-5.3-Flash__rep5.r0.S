/* -------------------------------------------------------------------------
 * heat3d — 3D 7-point heat stencil, two half-steps per time step.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Layout: element (i, j, k) of an array is at ((long)i*n + j)*n + k.
 * Each half step performs, for every interior point (1 <= i,j,k <= n-2):
 *
 *     dst[i][j][k] = src[i][j][k]
 *          + 0.125 * (  src[i-1][j][k] + src[i+1][j][k]
 *                     + src[i][j-1][k] + src[i][j+1][k]
 *                     + src[i][j][k-1] + src[i][j][k+1]
 *                     - 6*src[i][j][k] )
 *
 * One time step = one half step A->B followed by one half step B->A,
 * implemented by swapping the src/dst register pair.  The interior row
 * sum is reassociated as 0.125*( (s_ik + s_jk) + (2c + s_i) ), which is
 * mathematically identical to the expression above.
 *
 * Row vectorization (4 doubles / vector, AVX + AVX2), arbitrary n, the
 * row-tail (m % 4 elements) is done in scalar AVX math.  No calls, no
 * AVX-512.  GNU as, AT&T syntax, System V AMD64.
 * ------------------------------------------------------------------------- */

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
    subq    $8, %rsp               /* keep %rsp 16-byte aligned */

    leaq    (%rdi,%rdi), %rbx      /* %rbx = 2*tsteps half-steps */
    movq    %rsi, %rbp             /* %rbp = n                   */
    movq    %rdx, %r12             /* %r12 = current source      */
    movq    %rcx, %r13             /* %r13 = current destination */

    vbroadcastsd .LC125(%rip), %ymm15   /* {0.125 x 4} */

.Lhalf_step:
    /* ---------------- per-half-step constants ---------------- */
    movq    %rbp, %r10
    subq    $2, %r10               /* m = n-2; also i-loop counter */
    movq    %r10, %rcx
    shrq    $2, %rcx               /* full vectors per row = m/4   */
    movq    %r10, %r11
    andq    $3, %r11               /* scalar tail per row = m & 3  */
    movq    %rbp, %r8
    shlq    $3, %r8                /* row stride  = 8*n  bytes     */
    movq    %r8, %r9
    negq    %r9                    /* -row stride                  */
    movq    %r8, %r14
    imulq   %rbp, %r14             /* plane stride = 8*n*n bytes   */
    movq    %r14, %r15
    negq    %r15                   /* -plane stride                */

    /* ---------------- loop over planes (i = n-2 .. 1) ---------------- */
.Li_loop:
    movq    %r10, %rax
    imulq   %r14, %rax             /* i * plane stride             */
    leaq    (%r12,%rax), %rdi      /* src row (i, j=1), at k=1     */
    addq    %r8, %rdi
    leaq    (%r13,%rax), %rdx      /* dst row (i, j=1), at k=1     */
    addq    %r8, %rdx
    addq    $8, %rdi
    addq    $8, %rdx
    leaq    -2(%rbp), %rsi         /* j-loop counter = n-2         */

    /* ---------------- loop over rows (j = n-2 .. 1) ---------------- */
.Lj_loop:
    testq   %rcx, %rcx             /* any full vectors?            */
    jz      .Lrow_scalar
    movq    %rcx, %rax

    /* Vector body: %rdi -> center 4 doubles at k = 4v+1 .. 4v+4.
     * Loads: [rdi] center, [rdi+8] k+1, [rdi-8] k-1,
     *        [rdi+-rowstride] j+-1, [rdi+-planestride] i+-1.        */
.Lvec_loop:
    vmovupd (%rdi),      %ymm0
    vmovupd 8(%rdi),     %ymm1
    vmovupd -8(%rdi),    %ymm2
    vmovupd (%rdi,%r8),  %ymm3
    vmovupd (%rdi,%r9),  %ymm4
    vmovupd (%rdi,%r14), %ymm5
    vmovupd (%rdi,%r15), %ymm6
    addq    $32, %rdi
    vaddpd  %ymm2, %ymm1, %ymm1   /* cp   + cm        */
    vaddpd  %ymm4, %ymm3, %ymm3   /* jp   + jn        */
    vaddpd  %ymm6, %ymm5, %ymm5   /* ip   + im        */
    vaddpd  %ymm0, %ymm0, %ymm0   /* 2*center         */
    vaddpd  %ymm1, %ymm3, %ymm3   /* (cp+cm)+(jp+jn)  */
    vaddpd  %ymm5, %ymm0, %ymm0   /* (ip+im)+2c       */
    vaddpd  %ymm3, %ymm0, %ymm0   /* total            */
    vmulpd  %ymm15, %ymm0, %ymm0  /* * 0.125          */
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    decq    %rax
    jne     .Lvec_loop

    /* Scalar tail: m % 4 interior elements of this row.          */
.Lrow_scalar:
    testq   %r11, %r11
    jz      .Lrow_adv
    movq    %r11, %rax
.Lsca_loop:
    vmovsd  (%rdi),      %xmm0
    vmovsd  8(%rdi),     %xmm1
    vmovsd  -8(%rdi),    %xmm2
    vmovsd  (%rdi,%r8),  %xmm3
    vmovsd  (%rdi,%r9),  %xmm4
    vmovsd  (%rdi,%r14), %xmm5
    vmovsd  (%rdi,%r15), %xmm6
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdi
    addq    $8, %rdx
    decq    %rax
    jne     .Lsca_loop

    /* Advance to next row: after 32*T + 8*rem of pointer moving,
     * 8*m bytes were consumed; 8*n - 8*m = 16 bytes remain.       */
.Lrow_adv:
    addq    $16, %rdi
    addq    $16, %rdx
    decq    %rsi
    jne     .Lj_loop
    decq    %r10
    jne     .Li_loop

    xchgq   %r12, %r13             /* next half step reverses direction */
    decq    %rbx
    jne     .Lhalf_step

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align  32
.LC125:
    .double 0.125
