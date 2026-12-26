/*******************************************************************************
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps   (>= 1)
 *   rsi = n        (>= 3)
 *   rdx = A
 *   rcx = B
 *
 * Each time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3    for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3    for 1 <= i <= n-2
 *
 * Boundary elements (index 0 and n-1 of both arrays) are never written.
 *
 * Uses AVX (4 doubles / ymm). 16 elements per main-loop iteration,
 * then a 4-wide loop, then a scalar tail. Only caller-saved registers
 * are used; no other functions are called.
 ******************************************************************************/

    .macro JACOBI_PASS SRC, DST
    /* Compute DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3, 1 <= i <= n-2.
       Clobbers rax, r9, r10, ymm0-ymm14. ymm15 holds 3.0. */
    mov     %r8, %rax              /* remaining interior elements */
    lea     8(\SRC), %r9           /* r9  = &SRC[1], walks forward */
    lea     8(\DST), %r10          /* r10 = &DST[1], walks forward */

    .p2align 4
1:  /* ---------------- 16 elements per iteration ---------------- */
    cmp     $16, %rax
    jb      2f
    /* elements i .. i+3 */
    vmovupd -8(%r9), %ymm0         /* SRC[i-1..i+2] */
    vmovupd (%r9), %ymm1           /* SRC[i..i+3]   */
    vmovupd 8(%r9), %ymm2          /* SRC[i+1..i+4] */
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)
    /* elements i+4 .. i+7 */
    vmovupd 24(%r9), %ymm4
    vmovupd 32(%r9), %ymm5
    vmovupd 40(%r9), %ymm6
    vaddpd  %ymm5, %ymm4, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vdivpd  %ymm15, %ymm7, %ymm7
    vmovupd %ymm7, 32(%r10)
    /* elements i+8 .. i+11 */
    vmovupd 56(%r9), %ymm8
    vmovupd 64(%r9), %ymm9
    vmovupd 72(%r9), %ymm10
    vaddpd  %ymm9, %ymm8, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vdivpd  %ymm15, %ymm11, %ymm11
    vmovupd %ymm11, 64(%r10)
    /* elements i+12 .. i+15 */
    vmovupd 88(%r9), %ymm12
    vmovupd 96(%r9), %ymm13
    vmovupd 104(%r9), %ymm14
    vaddpd  %ymm13, %ymm12, %ymm0
    vaddpd  %ymm14, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 96(%r10)

    add     $128, %r9
    add     $128, %r10
    sub     $16, %rax
    jmp     1b

    .p2align 4
2:  /* ---------------- 4 elements per iteration ----------------- */
    cmp     $4, %rax
    jb      3f
    vmovupd -8(%r9), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd 8(%r9), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)
    add     $32, %r9
    add     $32, %r10
    sub     $4, %rax
    jmp     2b

3:  /* ---------------- scalar tail (0..3 elements) -------------- */
    test    %rax, %rax
    jle     5f
    .p2align 4
4:
    vmovsd  -8(%r9), %xmm0
    vmovsd  (%r9), %xmm1
    vmovsd  8(%r9), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vdivsd  %xmm15, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10)
    add     $8, %r9
    add     $8, %r10
    dec     %rax
    jne     4b
5:
    .endm

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    vbroadcastsd .LCthree(%rip), %ymm15   /* divisor 3.0 */
    lea     -2(%rsi), %r8                 /* r8 = n - 2 = interior count */

    .p2align 4
.Ltstep:                                  /* tsteps >= 1: do-while loop */
    JACOBI_PASS %rdx, %rcx                /* B = stencil(A) */
    JACOBI_PASS %rcx, %rdx                /* A = stencil(B) */
    sub     $1, %rdi
    jne     .Ltstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .p2align 3
.LCthree:
    .double 3.0
