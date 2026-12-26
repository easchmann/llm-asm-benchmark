/* jacobi1d: 3-point Jacobi stencil, double precision
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Implemented as 2*tsteps identical "half steps" with src/dst swapped.
 * Division by 3.0 is a real divide (not reciprocal multiply) so the result
 * is bit-identical to the straightforward C code.
 */

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    testq   %rdi, %rdi              /* tsteps <= 0 ? */
    jle     .Lret

    movq    %rsi, %r8
    subq    $2, %r8                 /* m = n - 2  (# interior points) */
    jle     .Lret

    leaq    (%rdi,%rdi), %r9        /* half steps = 2 * tsteps */
    movq    %rdx, %r10              /* src */
    movq    %rcx, %r11              /* dst */

    vbroadcastsd .LC3(%rip), %ymm15 /* {3.0,3.0,3.0,3.0}, xmm15 low = 3.0 */

/* ---------------- one half step: dst[i] = (src[i-1]+src[i]+src[i+1])/3 ---- */
.Lhalf:
    xorl    %eax, %eax              /* j = 0 ; i = j+1 */

    movq    %r8, %rdi
    subq    $8, %rdi                /* limit = m - 8 */
    js      .Ltail4                 /* m < 8 -> no 8-wide iterations */

    .align 16
.Lv8:
    /* first 4 outputs: dst[j+1..j+4] */
    vmovupd   (%r10,%rax,8), %ymm0          /* src[j   .. j+3] */
    vaddpd   8(%r10,%rax,8), %ymm0, %ymm0   /* + src[j+1 .. j+4] */
    vaddpd  16(%r10,%rax,8), %ymm0, %ymm0   /* + src[j+2 .. j+5] */
    /* next 4 outputs: dst[j+5..j+8] */
    vmovupd 32(%r10,%rax,8), %ymm1          /* src[j+4 .. j+7] */
    vaddpd  40(%r10,%rax,8), %ymm1, %ymm1   /* + src[j+5 .. j+8] */
    vaddpd  48(%r10,%rax,8), %ymm1, %ymm1   /* + src[j+6 .. j+9] */

    vdivpd  %ymm15, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm1, %ymm1

    vmovupd %ymm0,  8(%r11,%rax,8)
    vmovupd %ymm1, 40(%r11,%rax,8)

    addq    $8, %rax
    cmpq    %rdi, %rax
    jle     .Lv8

.Ltail4:
    movq    %r8, %rdi
    subq    $4, %rdi                /* limit = m - 4 */
    cmpq    %rdi, %rax
    jg      .Ltail1

    vmovupd   (%r10,%rax,8), %ymm0
    vaddpd   8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  16(%r10,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r11,%rax,8)
    addq    $4, %rax

.Ltail1:
    cmpq    %r8, %rax
    jge     .Lhalfdone

    .align 16
.Ls1:
    vmovsd    (%r10,%rax,8), %xmm0
    vaddsd   8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  16(%r10,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r11,%rax,8)
    incq    %rax
    cmpq    %r8, %rax
    jl      .Ls1

.Lhalfdone:
    /* swap src and dst */
    movq    %r10, %rdi
    movq    %r11, %r10
    movq    %rdi, %r11

    decq    %r9
    jnz     .Lhalf

    vzeroupper
.Lret:
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
