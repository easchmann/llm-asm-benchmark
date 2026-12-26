/* jacobi2d: 2-D 5-point Jacobi stencil, AVX implementation
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each timestep performs two sweeps (A->B, then B->A), so the whole
 * computation is 2*tsteps sweeps of the same kernel with the source and
 * destination pointers exchanged.
 *
 * Summation order matches the C source exactly:
 *     0.2 * ((((c + left) + right) + down) + up)
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .align  16
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r8               /* src = A                        */
    movq    %rcx, %r9               /* dst = B                        */

    movq    %rsi, %r12
    shlq    $3, %r12                /* stride (bytes) = n*8            */

    movq    %rsi, %r14
    subq    $2, %r14                /* m = n-2  (>= 1 since n >= 3)    */

    leaq    (%rdi,%rdi), %r13       /* sweeps = 2*tsteps               */
    testq   %r13, %r13
    jle     .Ldone

    /* loop-trip-count decomposition of the j range (constant) */
    movq    %r14, %rdi
    shrq    $3, %rdi                /* number of 8-wide blocks         */
    movq    %r14, %rbp
    shrq    $2, %rbp
    andq    $1, %rbp                /* one extra 4-wide block?         */
    movq    %r14, %rdx
    andq    $3, %rdx                /* scalar remainder (0..3)         */

    vbroadcastsd .Lc02(%rip), %ymm15   /* ymm15 = {0.2,0.2,0.2,0.2}    */

/* ---------------------------------------------------------------- */
.Lsweep:
    movq    %r8, %rax               /* rowq = src + (i-1)*stride, i=1  */
    leaq    (%r9,%r12), %rbx        /* rowd = dst + i*stride,     i=1  */
    movq    %r14, %r15              /* rows to process = n-2           */

    .align  16
.Lrow:
    movq    %rax, %r10              /* q  : row i-1 of src             */
    movq    %rbx, %r11              /* pd : row i   of dst             */

    movq    %rdi, %rcx
    testq   %rcx, %rcx
    je      .Lblk4

    .align  16
.Lblk8:
    vmovupd 8(%r10,%r12), %ymm0             /* center j..j+3           */
    vmovupd 40(%r10,%r12), %ymm1            /* center j+4..j+7         */
    vaddpd  (%r10,%r12), %ymm0, %ymm0       /* + left                  */
    vaddpd  32(%r10,%r12), %ymm1, %ymm1
    vaddpd  16(%r10,%r12), %ymm0, %ymm0     /* + right                 */
    vaddpd  48(%r10,%r12), %ymm1, %ymm1
    vaddpd  8(%r10,%r12,2), %ymm0, %ymm0    /* + down (row i+1)        */
    vaddpd  40(%r10,%r12,2), %ymm1, %ymm1
    vaddpd  8(%r10), %ymm0, %ymm0           /* + up   (row i-1)        */
    vaddpd  40(%r10), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, 8(%r11)
    vmovupd %ymm1, 40(%r11)
    addq    $64, %r10
    addq    $64, %r11
    decq    %rcx
    jne     .Lblk8

.Lblk4:
    testq   %rbp, %rbp
    je      .Lrem
    vmovupd 8(%r10,%r12), %ymm0
    vaddpd  (%r10,%r12), %ymm0, %ymm0
    vaddpd  16(%r10,%r12), %ymm0, %ymm0
    vaddpd  8(%r10,%r12,2), %ymm0, %ymm0
    vaddpd  8(%r10), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r11)
    addq    $32, %r10
    addq    $32, %r11

.Lrem:
    movq    %rdx, %rcx
    testq   %rcx, %rcx
    je      .Lrowdone

    .align  16
.Lremloop:
    vmovsd  8(%r10,%r12), %xmm0
    vaddsd  (%r10,%r12), %xmm0, %xmm0
    vaddsd  16(%r10,%r12), %xmm0, %xmm0
    vaddsd  8(%r10,%r12,2), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jne     .Lremloop

.Lrowdone:
    addq    %r12, %rax
    addq    %r12, %rbx
    decq    %r15
    jne     .Lrow

    /* swap src and dst for the next sweep */
    xchgq   %r8, %r9
    decq    %r13
    jne     .Lsweep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
