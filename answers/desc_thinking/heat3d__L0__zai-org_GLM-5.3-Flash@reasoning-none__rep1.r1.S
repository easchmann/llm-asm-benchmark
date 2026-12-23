/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 * Uses AVX (256-bit) only - no AVX-512, no FMA.  Every output element is
 * produced with exactly the same floating-point operation order as the
 * scalar C code:
 *
 *   m1 = 0.125*((c+1) - 2c + (c-1)) ; m2 = 0.125*(j+1 - 2c + j-1)
 *   m3 = 0.125*(k+1 - 2c + k-1)     ; res = m1 + m2 + m3 + c
 *
 * Addressing (bug fixed here): the i-plane byte offset (r15, += r13 per
 * plane) and the j-row byte offset (rsi, = n*8+8 for j=1, += r14 per row)
 * are kept separate; the row working pointers rax/rdx are recomputed as
 * base + r15 + rsi at the top of every j iteration, so each row starts
 * exactly at k=1 (the earlier version let the pointers drift by (n-2)*8
 * bytes per row, reading and writing wrong locations).
 *
 * Register map:
 *   rbx = A base     rbp = B base      r8  = -(n*n*8)    r9  = -(n*8)
 *   r12 = n-2        r13 = n*n*8       r14 = n*8
 *   r10 = (n-2)>>2   r11 = (n-2)&3     r15 = i-plane offset (bytes)
 *   rsi = j-row offset (bytes)         rax/rdx = inner working pointers
 *   ymm15 = broadcast 0.125, ymm0-7 / xmm0-7 scratch
 *   stack: [rsp] = time steps left, [rsp+8] = i rows left
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align  8
.Lhalf:
    .double 0.125                       /* exact power of two */

    .text
    .p2align 4

/* ------------------------------------------------------------------ */
/* DO_PHASE src, dst :                                                 */
/*   for all interior i,j,k :  dst[i,j,k] = stencil(src[i,j,k])         */
/* ------------------------------------------------------------------ */
.macro  DO_PHASE src, dst
    movq    %r13, %r15              /* plane offset for i = 1: n*n*8         */
    movq    %r12, 8(%rsp)           /* i counter = n-2                       */
.Lirow\@:
    leaq    8(%r14), %rsi           /* row offset for j = 1: n*8 + 8         */
    movq    %r12, %rdi              /* j counter = n-2                       */
.Ljrow\@:
    leaq    (\src,%r15,1), %rax
    addq    %rsi, %rax              /* rax -> &src[i][j][1]                  */
    leaq    (\dst,%r15,1), %rdx
    addq    %rsi, %rdx              /* rdx -> &dst[i][j][1]                  */
    movq    %r10, %rcx              /* number of full 4-lane blocks          */
    testq   %rcx, %rcx
    jz      .Lskvec\@
    .p2align 4
.Lvloop\@:
    vmovupd  (%rax),        %ymm0                /* c                             */
    vaddpd   %ymm0,  %ymm0, %ymm7                /* 2c                            */
    vmovupd  (%rax,%r13,1), %ymm1                /* src[i+1][j][k..k+3]           */
    vsubpd   %ymm7,  %ymm1, %ymm1                /* ip1 - 2c                      */
    vaddpd   (%rax,%r8,1),  %ymm1, %ymm1         /* + src[i-1][j][k..k+3]         */
    vmulpd   %ymm15, %ymm1, %ymm1                /* m1                            */
    vmovupd  (%rax,%r14,1), %ymm3                /* src[i][j+1][k..k+3]           */
    vsubpd   %ymm7,  %ymm3, %ymm3                /* jp1 - 2c                      */
    vaddpd   (%rax,%r9,1),  %ymm3, %ymm3         /* + src[i][j-1][k..k+3]         */
    vmulpd   %ymm15, %ymm3, %ymm3                /* m2                            */
    vmovupd  8(%rax),      %ymm5                 /* src[i][j][k+1..k+4]           */
    vsubpd   %ymm7,  %ymm5, %ymm5                /* kp1 - 2c                      */
    vaddpd   -8(%rax),     %ymm5, %ymm5          /* + src[i][j][k-1..k+2]         */
    vmulpd   %ymm15, %ymm5, %ymm5                /* m3                            */
    vaddpd   %ymm3, %ymm1, %ymm1                 /* m1 + m2                       */
    vaddpd   %ymm5, %ymm1, %ymm1                 /*      + m3                     */
    vaddpd   %ymm0, %ymm1, %ymm1                 /*      + c                      */
    vmovupd  %ymm1, (%rdx)
    addq     $32, %rax
    addq     $32, %rdx
    decq     %rcx
    jnz      .Lvloop\@
.Lskvec\@:
    movq    %r11, %rcx              /* scalar remainder (0..3 elements)      */
    testq   %rcx, %rcx
    jz      .Ljnext\@
.Lsloop\@:
    vmovsd  (%rax),        %xmm0                 /* c                             */
    vmovsd  8(%rax),       %xmm1                 /* kp1                           */
    vmovsd  -8(%rax),      %xmm2                 /* km1                           */
    vmovsd  (%rax,%r13,1), %xmm3                 /* ip1                           */
    vmovsd  (%rax,%r8,1),  %xmm4                 /* im1                           */
    vmovsd  (%rax,%r14,1), %xmm5                 /* jp1                           */
    vmovsd  (%rax,%r9,1),  %xmm6                 /* jm1                           */
    vaddsd  %xmm0,  %xmm0, %xmm7                 /* 2c                            */
    vsubsd  %xmm7,  %xmm3, %xmm3                 /* ip1 - 2c                      */
    vaddsd  %xmm4,  %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3                 /* m1                            */
    vsubsd  %xmm7,  %xmm5, %xmm5                 /* jp1 - 2c                      */
    vaddsd  %xmm6,  %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5                 /* m2                            */
    vsubsd  %xmm7,  %xmm1, %xmm1                 /* kp1 - 2c                      */
    vaddsd  %xmm2,  %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1                 /* m3                            */
    vaddsd  %xmm5,  %xmm3, %xmm3                 /* m1 + m2                       */
    vaddsd  %xmm1,  %xmm3, %xmm3                 /*      + m3                     */
    vaddsd  %xmm0,  %xmm3, %xmm3                 /*      + c                      */
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lsloop\@
.Ljnext\@:
    addq    %r14, %rsi              /* advance rsi to row j+1                */
    decq    %rdi
    jnz     .Ljrow\@
    addq    %r13, %r15              /* advance r15 to plane i+1              */
    decq    8(%rsp)
    jnz     .Lirow\@
.endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               /* [rsp]: time steps, [rsp+8]: i rows    */

    movq    %rdi, (%rsp)            /* tsteps                                */
    movq    %rdx, %rbx              /* A                                     */
    movq    %rcx, %rbp              /* B                                     */
    movq    %rsi, %rax              /* n                                     */

    movq    %rax, %r13
    imulq   %rax, %r13
    shlq    $3, %r13                /* r13 = n*n*8                           */
    movq    %rax, %r14
    shlq    $3, %r14                /* r14 = n*8                             */
    movq    %r13, %r8
    negq    %r8                     /* r8  = -(n*n*8): (i-1) plane index     */
    movq    %r14, %r9
    negq    %r9                     /* r9  = -(n*8):   (j-1) row index       */
    subq    $2, %rax
    movq    %rax, %r12              /* r12 = n-2 (interior length L)         */
    movq    %r12, %r10
    shrq    $2, %r10                /* r10 = L>>2 full 4-lane blocks         */
    movq    %r12, %r11
    andq    $3, %r11                /* r11 = L&3 scalar tail elements        */

    vbroadcastsd .Lhalf(%rip), %ymm15

    testq   %rdi, %rdi
    jz      .Ldone
.Ltimeloop:
    DO_PHASE %rbx, %rbp             /* B <- stencil(A)                       */
    DO_PHASE %rbp, %rbx             /* A <- stencil(B)                       */
    decq    (%rsp)
    jnz     .Ltimeloop
.Ldone:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
