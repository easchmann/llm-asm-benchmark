/* jacobi1d.s — Jacobi 1D stencil, x86-64 GNU assembler, AT&T syntax (System V ABI)
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 */

    .section .rodata
    .align 32
.LC3:
    .quad 0x4008000000000000        /* 3.0 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* Macro for one sweeping pass:
 *   dst[1 .. n-2] = (src[i-1] + src[i] + src[i+1]) / 3.0
 * %1 = source array register, %2 = destination register.
 * Vector body processes 4 doubles per iteration with three unaligned
 * 256-bit loads (no cross-lane shuffles needed). A scalar loop handles
 * the 1..4 remaining elements. */
.macro PASS src, dst
    leaq    -3(%r13), %r11          /* nv = max # of 4-wide iterations = (n-3)>>2 */
    movq    %\src, %r8              /* r8 -> src[0]  (i.e. src[i-1] for first i=1)  */
    leaq    8(%\dst), %r9           /* r9 -> dst[1]                                 */
    shrq    $2, %r11
    movq    %r11, %r10              /* save nv                                      */
    testq   %r11, %r11
    jz      .Ltail\@
.Lvec\@:
    vmovupd (%r8), %ymm0            /* src[i-1 .. i+2] */
    vmovupd 8(%r8), %ymm1           /* src[i   .. i+3] */
    vmovupd 16(%r8), %ymm2          /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0     /* (src[i-1] + src[i]) lane-wise                */
    vaddpd  %ymm2, %ymm0, %ymm0     /* + src[i+1]                                   */
    vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0                                        */
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %r11
    jnz     .Lvec\@
.Ltail\@:
    movq    %r10, %r11
    shlq    $2, %r11                /* 4*nv                                          */
    leaq    -2(%r13), %rax          /* m = n-2                                       */
    subq    %r11, %rax              /* remaining scalar iterations (1..4)            */
    testq   %rax, %rax
    jz      .Ldone\@
.Lsc\@:
    vmovsd  (%r8), %xmm0            /* src[i-1]                                      */
    vmovsd  8(%r8), %xmm1           /* src[i]                                        */
    vmovsd  16(%r8), %xmm2          /* src[i+1]                                      */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Lsc\@
.Ldone\@:
.endm

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* tsteps */
    movq    %rsi, %r13              /* n     */
    movq    %rdx, %r14              /* A     */
    movq    %rcx, %r15              /* B     */

    vbroadcastsd .LC3_0(%rip), %ymm15   /* ymm15/xmm15 = 3.0 */

.Ltime_loop:
    /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 */
    PASS    %r14, %r15
    /* A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    PASS    %r15, %r14

    decq    %r12
    jnz     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d
