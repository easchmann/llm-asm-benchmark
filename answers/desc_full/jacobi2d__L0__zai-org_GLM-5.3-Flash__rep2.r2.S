/* jacobi2d: 5-point Jacobi stencil, SSE2/AVX, GNU as (AT&T), System V x86-64
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * One "half timestep" (macro STEP):
 *   dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
 *                       + src[(i+1)*n+j] + src[(i-1)*n+j])
 * for 1 <= i,j <= n-2.
 *
 * Fixed helper registers set up once in jacobi2d:
 *   %r12   = n*8            (row stride in bytes)
 *   %r13   = (n-2)*8        (last interior column's byte offset j*8)
 *   %r14   = (n-2)*8 - 24   (last column a 4-wide vector block may start at)
 *   %ymm15 = broadcast 0.2
 *
 * Inner offsets: %r9 runs over j*8 for j = 1 .. n-2 (starts at 8).
 * Vector block covers columns j..j+3, valid while j+3 <= n-2
 * (i.e. r9 <= r13-24; signed compare so small n skips the vector loop).
 */

    .text

    .macro STEP src, dst
    movq    \src, %rax              /* rax = row above (starts at row 0)  */
    movq    \src, %r8
    addq    %r12, %r8               /* r8  = center row (starts row 1)    */
    leaq    (%r8,%r12), %r10        /* r10 = row below (starts row 2)     */
    movq    \dst, %r11
    addq    %r12, %r11              /* r11 = dst row (starts row 1)       */
    movq    %r13, %rsi
    shrq    $3, %rsi                /* number of interior rows = n-2      */
.LiLoop\@:
    movl    $8, %r9d                /* r9 = byte offset of column j (=j*8) */
.LvLoop\@:
    cmpq    %r14, %r9
    jg      .Ltail\@                /* no room for a full 4-wide block    */
    vmovupd (%rax,%r9), %ymm0       /* up[j..j+3]                         */
    vmovupd -8(%r8,%r9), %ymm1      /* left[j-1..j+2]                     */
    vmovupd (%r8,%r9), %ymm2        /* center[j..j+3]                     */
    vmovupd 8(%r8,%r9), %ymm3       /* right[j+1..j+4]                    */
    vmovupd (%r10,%r9), %ymm4       /* down[j..j+3]                       */
    vaddpd  %ymm1, %ymm2, %ymm2     /* c + l                              */
    vaddpd  %ymm3, %ymm2, %ymm2     /*   + r                              */
    vaddpd  %ymm4, %ymm2, %ymm2     /*   + down                           */
    vaddpd  %ymm0, %ymm2, %ymm2     /*   + up                             */
    vmulpd  %ymm15, %ymm2, %ymm2    /*   * 0.2                            */
    vmovupd %ymm2, (%r11,%r9)
    addq    $32, %r9
    jmp     .LvLoop\@
.Ltail\@:
.LtLoop\@:
    cmpq    %r13, %r9
    ja      .LrowDone\@             /* done when r9 > (n-2)*8             */
    vmovsd  (%rax,%r9), %xmm0       /* up                                 */
    vmovsd  -8(%r8,%r9), %xmm1      /* left                               */
    vmovsd  (%r8,%r9), %xmm2        /* center                             */
    vmovsd  8(%r8,%r9), %xmm3       /* right                              */
    vmovsd  (%r10,%r9), %xmm4       /* down                               */
    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r9)
    addq    $8, %r9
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
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %r12
    shlq    $3, %r12                /* r12 = n*8 bytes per row            */
    leaq    -2(%rsi), %r13
    shlq    $3, %r13                /* r13 = (n-2)*8                      */
    leaq    -24(%r13), %r14         /* r14 = (n-2)*8 - 24 (vector bound)  */

    vmovddup .LC0(%rip), %ymm15     /* ymm15 = {0.2, 0.2, 0.2, 0.2}       */

.Ltime:
    STEP    %rdx, %rcx              /* B = stencil(A)                     */
    STEP    %rcx, %rdx              /* A = stencil(B)                     */
    decq    %rdi
    jnz     .Ltime

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size   jacobi2d, . - jacobi2d
