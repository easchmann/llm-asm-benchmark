/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Repeated tsteps times:
 *    for i = 1 .. n-2 : B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *    for i = 1 .. n-2 : A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * Elements 0 and n-1 of both arrays are never written.
 *
 * Implementation: AVX packed runs of 4 interior elements, matching the
 * C evaluation order ((x+y)+z) and an exact division by 3.0, followed by
 * a scalar tail for the remaining 0..3 elements.  Everything is done with
 * unaligned accesses, so no assumption is made about the alignment of A/B.
 */

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    /* r8 = n-2 = number of interior elements */
    leaq    -2(%rsi), %r8
    testq   %r8, %r8
    jle     .Lret
    testq   %rdi, %rdi
    jle     .Lret

    /* ymm0 = [3.0, 3.0, 3.0, 3.0]; xmm0 (low lane) = 3.0 for scalar work */
    vbroadcastsd .LC0(%rip), %ymm0

    .p2align 4
.Ltstep:
    /* --------------------------------------------------------------
     * phase 1 : B[i] = (A[i-1] + A[i] + A[i+1]) / 3
     * -------------------------------------------------------------- */
    movq    %r8, %r9
    shrq    $2, %r9                 /* r9 = (n-2)/4  vector groups      */
    movq    %rdx, %r11              /* r11 = &A[4*j]                    */
    movq    %rcx, %r10              /* r10 = &B[4*j]                    */
    movq    %r9, %rax
    testq   %rax, %rax
    jz      .Lv1end

    .p2align 4
.Lv1:
    vmovupd (%r11), %ymm1           /* A[i-1] .. A[i+2]                 */
    vmovupd 8(%r11), %ymm2          /* A[i]   .. A[i+3]                 */
    vmovupd 16(%r11), %ymm3         /* A[i+1] .. A[i+4]                 */
    vaddpd  %ymm2, %ymm1, %ymm1     /* (A[i-1] + A[i]) + ..             */
    vaddpd  %ymm3, %ymm1, %ymm1     /* ... + A[i+1]                     */
    vdivpd  %ymm0, %ymm1, %ymm1     /* / 3.0                            */
    vmovupd %ymm1, 8(%r10)          /* B[i] .. B[i+3]                   */
    addq    $32, %r11
    addq    $32, %r10
    decq    %rax
    jnz     .Lv1

.Lv1end:
    movq    %r8, %rax
    andq    $3, %rax                /* remaining 0..3 elements          */
    jz      .Ls1end
.Ls1:
    vmovsd  (%r11), %xmm1           /* A[i-1]                           */
    vaddsd  8(%r11), %xmm1, %xmm1   /* A[i-1] + A[i]                    */
    vaddsd  16(%r11), %xmm1, %xmm1  /* ... + A[i+1]                     */
    vdivsd  %xmm0, %xmm1, %xmm1     /* / 3.0                            */
    vmovsd  %xmm1, 8(%r10)          /* B[i]                             */
    addq    $8, %r11
    addq    $8, %r10
    decq    %rax
    jnz     .Ls1
.Ls1end:

    /* --------------------------------------------------------------
     * phase 2 : A[i] = (B[i-1] + B[i] + B[i+1]) / 3
     * -------------------------------------------------------------- */
    movq    %r8, %r9
    shrq    $2, %r9
    movq    %rcx, %r11              /* r11 = &B[4*j]                    */
    movq    %rdx, %r10              /* r10 = &A[4*j]                    */
    movq    %r9, %rax
    testq   %rax, %rax
    jz      .Lv2end

    .p2align 4
.Lv2:
    vmovupd (%r11), %ymm1
    vmovupd 8(%r11), %ymm2
    vmovupd 16(%r11), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vdivpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 8(%r10)
    addq    $32, %r11
    addq    $32, %r10
    decq    %rax
    jnz     .Lv2

.Lv2end:
    movq    %r8, %rax
    andq    $3, %rax
    jz      .Ls2end
.Ls2:
    vmovsd  (%r11), %xmm1
    vaddsd  8(%r11), %xmm1, %xmm1
    vaddsd  16(%r11), %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r10)
    addq    $8, %r11
    addq    $8, %r10
    decq    %rax
    jnz     .Ls2
.Ls2end:

    subq    $1, %rdi
    jnz     .Ltstep

.Lret:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 5
.LC0:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
