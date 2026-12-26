/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * For each tstep:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 * Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
 *
 * System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 * AVX/AVX2, GNU assembler, AT&T syntax.
 */

    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdx, %r12              /* r12 = A (byte address of A[0])  */
    movq    %rcx, %r13              /* r13 = B (byte address of B[0])  */
    leaq    -2(%rsi), %r14          /* r14 = c = n-2 (interior count)  */
    movq    %rdi, %rbx              /* rbx = tsteps                    */
    testq   %rbx, %rbx
    jle     .Ldone

    vbroadcastsd .LC0(%rip), %ymm4  /* ymm4 = (3,3,3,3) */

    .p2align 4
.Louter:
    /* ============ pass 1: B = f(A) : read A, write B ============ */
    movq    %r12, %r8               /* p = &A[i-1] (i starts at 1)     */
    leaq    8(%r13), %r9            /* q = &B[i]                       */
    movq    %r14, %r10
    shrq    $2, %r10                /* nvec = (n-2)/4                  */
    je      .L1tail

    .p2align 4
.L1vec:
    vmovupd (%r8), %ymm0            /* A[i-1 .. i+2]                   */
    vmovupd 8(%r8), %ymm1           /* A[i   .. i+3]                   */
    vmovupd 16(%r8), %ymm2          /* A[i+1 .. i+4]                   */
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3     /* lane j: (A[i-1+j]+A[i+j])+A[i+1+j] */
    vdivpd  %ymm4, %ymm3, %ymm3     /* / 3.0                           */
    vmovupd %ymm3, (%r9)            /* B[i .. i+3]                     */
    addq    $32, %r8
    addq    $32, %r9
    decq    %r10
    jnz     .L1vec

.L1tail:
    movq    %r14, %r11
    andq    $3, %r11                /* ntail = (n-2) % 4               */
    je      .L2begin

    .p2align 4
.L1tailloop:
    vmovsd  (%r8), %xmm5            /* A[i-1]                          */
    vmovsd  8(%r8), %xmm6           /* A[i]                            */
    vmovsd  16(%r8), %xmm7          /* A[i+1]                          */
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5     /* (A[i-1] + A[i]) + A[i+1]        */
    vdivsd  .LC0(%rip), %xmm5, %xmm5/* / 3.0                           */
    vmovsd  %xmm5, (%r9)            /* B[i]                            */
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jnz     .L1tailloop

.L2begin:
    /* ============ pass 2: A = f(B) : read B, write A ============ */
    movq    %r13, %r8               /* p = &B[i-1]                     */
    leaq    8(%r12), %r9            /* q = &A[i]                       */
    movq    %r14, %r10
    shrq    $2, %r10                /* nvec = (n-2)/4                  */
    je      .L2tail

    .p2align 4
.L2vec:
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %r10
    jnz     .L2vec

.L2tail:
    movq    %r14, %r11
    andq    $3, %r11
    je      .Lnext

    .p2align 4
.L2tailloop:
    vmovsd  (%r8), %xmm5
    vmovsd  8(%r8), %xmm6
    vmovsd  16(%r8), %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5
    vdivsd  .LC0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jnz     .L2tailloop

.Lnext:
    decq    %rbx
    jnz     .Louter

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.LC0:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .section .note.GNU-stack,"",@progbits
