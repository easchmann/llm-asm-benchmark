/* jacobi2d: 5-point Jacobi stencil, SSE2/AVX2, GNU as (AT&T), System V x86-64 */

    .text

/*
 * Macro STEP src, dst
 *   Computes one "half timestep": for every interior element,
 *     dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
 *                         + src[(i-1)*n+j] + src[(i+1)*n+j])
 *   Uses fixed helper registers set up once in jacobi2d:
 *     %r12 = n*8        (row stride in bytes)
 *     %r13 = (n-2)*8    (interior width in bytes, scalar loop bound)
 *     %r14 = ((n-2)&~3)*8 (interior width handled by the vector loop)
 *     %ymm15 = broadcast 0.2
 *   Clobbers: %rax, %r8, %r9, %r10, %r11, %rsi and xmm/ymm registers.
 */
    .macro STEP src, dst
    movq    \src, %rax              /* rax = up row (starts at row 0)   */
    movq    \src, %r8               /* r8  = center row (starts row 1)  */
    addq    %r12, %r8
    leaq    (%r8,%r12), %r10        /* r10 = down row (starts row 2)    */
    movq    \dst, %r11              /* r11 = dst row (starts row 1)     */
    movq    %r13, %rsi
    shrq    $3, %rsi                /* number of interior rows = n-2    */
.LiLoop\@:
    xorl    %r9d, %r9d              /* r9 = byte offset j within row    */
.LvLoop\@:
    cmpl    %r14, %r9d
    jae     .Ltail\@
    vmovupd (%rax,%r9), %ymm0       /* up[j..j+3]                       */
    vmovupd -8(%r8,%r9), %ymm1      /* center[j-1..j+2]                 */
    vmovupd (%r8,%r9), %ymm2        /* center[j..j+3]                   */
    vmovupd 8(%r8,%r9), %ymm3       /* center[j+1..j+4]                 */
    vmovupd (%r10,%r9), %ymm4       /* down[j..j+3]                     */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9)
    addl    $32, %r9d
    jmp     .LvLoop\@
.Ltail\@:
.LtLoop\@:
    cmpl    %r13, %r9d
    jae     .LrowDone\@
    vmovsd  (%rax,%r9), %xmm0       /* up                               */
    vmovsd  -8(%r8,%r9), %xmm1      /* left                             */
    vmovsd  (%r8,%r9), %xmm2        /* center                           */
    vmovsd  8(%r8,%r9), %xmm3       /* right                            */
    vmovsd  (%r10,%r9), %xmm4       /* down                             */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9)
    addl    $8, %r9d
    jmp     .LtLoop\@
.LrowDone\@:
    addq    %r12, %rax
    addq    %r12, %r8
    addq    %r12, %r10
    addq    %r12, %r11
    decq    %rsi
    jnz     .LiLoop\@
    .endm

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .text
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %rbx              /* n (kept for all timesteps)       */
    movq    %rsi, %r12
    shlq    $3, %r12                /* r12 = n*8 bytes per row          */
    leaq    -2(%rsi), %r13
    shlq    $3, %r13                /* r13 = (n-2)*8 interior bytes     */
    movq    %r13, %r14
    andl    $-32, %r14d             /* r14 = portion done by AVX loop   */

    vmovddup .LC0(%rip), %ymm15     /* ymm15 = {0.2, 0.2, 0.2, 0.2}     */

    testq   %rdi, %rdi
    je      .Ldone

.Ltime:
    STEP    %rdx, %rcx              /* B = stencil(A)                   */
    STEP    %rcx, %rdx              /* A = stencil(B)                   */
    decq    %rdi
    jnz     .Ltime

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, . - jacobi2d
