/* heat3d: 3D 7-point Jacobi-style stencil, x86-64 / AVX
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *   B[i][j][k] = A[i][j][k] + 0.125*(A[i+1][j][k]-2A+A[i-1][j][k])
 *                           + 0.125*(A[i][j+1][k]-2A+A[i][j-1][k])
 *                           + 0.125*(A[i][j][k+1]-2A+A[i][j][k-1])
 *   then the same with A and B swapped
 *
 * The floating point operation order of the reference expression is
 * reproduced exactly (2*A is computed as A+A which is bit-exact, each
 * bracket is ((p - 2A) + m), and the four terms are added left to right).
 *
 * Vectorized over k with 256-bit AVX (4 doubles), scalar tail.
 *
 * Stack frame layout (relative to %rsp):
 *    0  : current source base pointer
 *    8  : current destination base pointer
 *   16  : source pointer of element (i,1,1)
 *   24  : destination pointer of element (i,1,1)
 *   32  : byte offset of element (1,1,1) = (n*n + n + 1)*8
 *   40  : n-2  (number of interior planes / rows)
 *
 * Persistent registers inside the sweep:
 *   rsi = n*8        (row stride, bytes)
 *   r14 = n*n*8      (plane stride, bytes)
 *   r15 = (n-2)*8    (interior row length, bytes)
 *   rcx = ((n-2)&~3)*8 (end offset of the vector part, bytes)
 *   r9  = remaining phases (2*tsteps)
 *   r8  = i counter, rbp = j counter
 *   r12 = src center ptr, r13 = dst ptr, r10 = i+1, r11 = i-1,
 *   rax = j+1, rbx = j-1, rdi = byte offset inside the row
 *   ymm15 = broadcast 0.125
 */

    .text
    .globl heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp

    movq    %rdx, 0(%rsp)             /* src = A */
    movq    %rcx, 8(%rsp)             /* dst = B */
    leaq    (%rdi,%rdi,1), %r9        /* phases = 2*tsteps */

    movq    %rsi, %r15
    subq    $2, %r15                  /* n-2 (>= 1) */
    movq    %r15, 40(%rsp)
    movq    %r15, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx                  /* vector end offset in bytes */
    shlq    $3, %r15                  /* total interior bytes per row */

    movq    %rsi, %rax
    imulq   %rax, %rax                /* n*n */
    shlq    $3, %rax
    movq    %rax, %r14                /* plane stride in bytes */
    shlq    $3, %rsi                  /* row stride in bytes */

    leaq    8(%r14,%rsi,1), %rdx      /* (n*n + n + 1)*8 */
    movq    %rdx, 32(%rsp)

    vbroadcastsd .LC0(%rip), %ymm15   /* 0.125 */

/* ---------------- loop over phases (2 per time step) ---------------- */
.Lphase:
    movq    0(%rsp), %rax
    addq    32(%rsp), %rax
    movq    %rax, 16(%rsp)            /* &src[1][1][1] */
    movq    8(%rsp), %rax
    addq    32(%rsp), %rax
    movq    %rax, 24(%rsp)            /* &dst[1][1][1] */
    movq    40(%rsp), %r8             /* i counter = n-2 */

/* ---------------- loop over i ---------------- */
.Li:
    movq    16(%rsp), %r12
    movq    24(%rsp), %r13
    movq    40(%rsp), %rbp            /* j counter = n-2 */

/* ---------------- loop over j ---------------- */
.Lj:
    leaq    (%r12,%r14,1), %r10       /* i+1 plane */
    movq    %r12, %r11
    subq    %r14, %r11                /* i-1 plane */
    leaq    (%r12,%rsi,1), %rax       /* j+1 row */
    movq    %r12, %rbx
    subq    %rsi, %rbx                /* j-1 row */

    xorl    %edi, %edi                /* byte offset within the row */
    testq   %rcx, %rcx
    jz      .Lktail

/* ---------------- vector loop over k (4 doubles) ---------------- */
    .p2align 4
.Lkvec:
    vmovupd (%r12,%rdi), %ymm0            /* c = A[i][j][k]      */
    vaddpd  %ymm0, %ymm0, %ymm1           /* 2*c                 */

    vmovupd (%r10,%rdi), %ymm2            /* A[i+1][j][k]        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r11,%rdi), %ymm2, %ymm2     /* t1                  */

    vmovupd (%rax,%rdi), %ymm3            /* A[i][j+1][k]        */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rbx,%rdi), %ymm3, %ymm3     /* t2                  */

    vmovupd 8(%r12,%rdi), %ymm4           /* A[i][j][k+1]        */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r12,%rdi), %ymm4, %ymm4   /* t3                  */

    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd %ymm0, (%r13,%rdi)

    addq    $32, %rdi
    cmpq    %rcx, %rdi
    jb      .Lkvec

/* ---------------- scalar tail over k ---------------- */
.Lktail:
    cmpq    %r15, %rdi
    jae     .Lkdone
    .p2align 4
.Lkscal:
    vmovsd  (%r12,%rdi), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%r10,%rdi), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%rdi), %xmm2, %xmm2

    vmovsd  (%rax,%rdi), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rbx,%rdi), %xmm3, %xmm3

    vmovsd  8(%r12,%rdi), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r12,%rdi), %xmm4, %xmm4

    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  %xmm0, (%r13,%rdi)

    addq    $8, %rdi
    cmpq    %r15, %rdi
    jb      .Lkscal

.Lkdone:
    addq    %rsi, %r12                /* next j row */
    addq    %rsi, %r13
    decq    %rbp
    jnz     .Lj

    movq    16(%rsp), %rax            /* next i plane */
    addq    %r14, %rax
    movq    %rax, 16(%rsp)
    movq    24(%rsp), %rax
    addq    %r14, %rax
    movq    %rax, 24(%rsp)
    decq    %r8
    jnz     .Li

    movq    0(%rsp), %rax             /* swap src and dst */
    movq    8(%rsp), %rdx
    movq    %rdx, 0(%rsp)
    movq    %rax, 8(%rsp)
    decq    %r9
    jnz     .Lphase

    vzeroupper
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
