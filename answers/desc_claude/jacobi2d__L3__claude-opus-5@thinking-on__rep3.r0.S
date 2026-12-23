/* jacobi2d: PolyBench-style 2-D Jacobi stencil, x86-64 / AVX
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++)
 *       for (j = 1; j < n-1; j++)
 *         B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]);
 *     for (i = 1; i < n-1; i++)
 *       for (j = 1; j < n-1; j++)
 *         A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]);
 *   }
 *
 * The summation order is kept identical to the C expression above so that the
 * results are bit-identical to a straightforward scalar implementation.
 */

    .section .rodata
    .align 8
.LC02:
    .double 0.2

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rax              /* tsteps                       */
    movq    %rsi, %r11              /* n                            */
    movq    %rdx, %r8               /* src = A                      */
    movq    %rcx, %r9               /* dst = B                      */

    cmpq    $3, %r11
    jl      .Ldone                  /* nothing to do for n < 3      */
    testq   %rax, %rax
    jle     .Ldone                  /* nothing to do for tsteps <= 0*/

    addq    %rax, %rax              /* 2*tsteps half sweeps         */
    movq    %rax, %r15

    movq    %r11, %r10
    shlq    $3, %r10                /* row stride in bytes = 8*n    */
    movq    %r11, %rbp
    subq    $2, %rbp                /* m = n-2 interior elements    */

    vbroadcastsd .LC02(%rip), %ymm15

/* ------------------------------------------------------------------ */
/* one half sweep: src -> dst                                          */
/* ------------------------------------------------------------------ */
.Lhalf:
    movq    $1, %rbx                /* i = 1                        */
    leaq    (%r8,%r10), %r12        /* src row i                    */
    leaq    (%r9,%r10), %r13        /* dst row i                    */

.Lrow:
    movq    %rbp, %rcx              /* remaining columns            */
    leaq    8(%r12), %rsi           /* &src[i][1]   (center)        */
    leaq    8(%r13), %rdi           /* &dst[i][1]                   */
    leaq    8(%r12,%r10), %rdx      /* &src[i+1][1] (down)          */
    movq    %r12, %r14
    subq    %r10, %r14
    addq    $8, %r14                /* &src[i-1][1] (up)            */

    cmpq    $16, %rcx
    jl      .Lv4chk

/* --- main loop: 16 doubles (4 x ymm) per iteration ---------------- */
.Lv16:
    vmovupd    (%rsi), %ymm0
    vmovupd  32(%rsi), %ymm1
    vmovupd  64(%rsi), %ymm2
    vmovupd  96(%rsi), %ymm3

    vaddpd   -8(%rsi), %ymm0, %ymm0
    vaddpd   24(%rsi), %ymm1, %ymm1
    vaddpd   56(%rsi), %ymm2, %ymm2
    vaddpd   88(%rsi), %ymm3, %ymm3

    vaddpd    8(%rsi), %ymm0, %ymm0
    vaddpd   40(%rsi), %ymm1, %ymm1
    vaddpd   72(%rsi), %ymm2, %ymm2
    vaddpd  104(%rsi), %ymm3, %ymm3

    vaddpd     (%rdx), %ymm0, %ymm0
    vaddpd   32(%rdx), %ymm1, %ymm1
    vaddpd   64(%rdx), %ymm2, %ymm2
    vaddpd   96(%rdx), %ymm3, %ymm3

    vaddpd     (%r14), %ymm0, %ymm0
    vaddpd   32(%r14), %ymm1, %ymm1
    vaddpd   64(%r14), %ymm2, %ymm2
    vaddpd   96(%r14), %ymm3, %ymm3

    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3

    vmovupd %ymm0,   (%rdi)
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)

    addq    $128, %rsi
    addq    $128, %rdi
    addq    $128, %rdx
    addq    $128, %r14
    subq    $16, %rcx
    cmpq    $16, %rcx
    jge     .Lv16

.Lv4chk:
    cmpq    $4, %rcx
    jl      .Lsclchk

/* --- 4 doubles per iteration -------------------------------------- */
.Lv4:
    vmovupd   (%rsi), %ymm0
    vaddpd  -8(%rsi), %ymm0, %ymm0
    vaddpd   8(%rsi), %ymm0, %ymm0
    vaddpd    (%rdx), %ymm0, %ymm0
    vaddpd    (%r14), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rdx
    addq    $32, %r14
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lv4

.Lsclchk:
    testq   %rcx, %rcx
    jle     .Lrowend

/* --- scalar tail --------------------------------------------------- */
.Lscalar:
    vmovsd    (%rsi), %xmm0
    vaddsd  -8(%rsi), %xmm0, %xmm0
    vaddsd   8(%rsi), %xmm0, %xmm0
    vaddsd    (%rdx), %xmm0, %xmm0
    vaddsd    (%r14), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    addq    $8, %r14
    decq    %rcx
    jnz     .Lscalar

.Lrowend:
    addq    %r10, %r12
    addq    %r10, %r13
    incq    %rbx
    cmpq    %rbp, %rbx              /* while i <= n-2               */
    jle     .Lrow

    /* swap src and dst for the next half sweep */
    xchgq   %r8, %r9
    decq    %r15
    jnz     .Lhalf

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
    .section .note.GNU-stack,"",@progbits
