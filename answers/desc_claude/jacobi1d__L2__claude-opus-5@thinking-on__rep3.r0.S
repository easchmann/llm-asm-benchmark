    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Elements 0 and n-1 are never written.
 * Division by 3.0 is performed with a real divide so that the results are
 * bit-identical to the straightforward C formulation.
 */

/*
 * One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for 1 <= i <= n-2.
 *
 * Uses:  %r8  = count of interior points (n-2), preserved
 *        %r10 = running index j = i-1 (0 .. count-1)
 *        %r11 = remaining elements
 *        %ymm15 = { 3.0, 3.0, 3.0, 3.0 }
 */
.macro STENCIL src, dst
    xor     %r10d, %r10d
    mov     %r8, %r11

    cmp     $8, %r11
    jb      2f
    /* main loop: 8 doubles per iteration (two 256-bit lanes) */
1:
    vmovupd   (\src,%r10,8), %ymm0        /* src[j+0 .. j+3]   = A[i-1..] */
    vmovupd  8(\src,%r10,8), %ymm1        /* src[j+1 .. j+4]   = A[i  ..] */
    vmovupd 16(\src,%r10,8), %ymm2        /* src[j+2 .. j+5]   = A[i+1..] */
    vmovupd 32(\src,%r10,8), %ymm3
    vmovupd 40(\src,%r10,8), %ymm4
    vmovupd 48(\src,%r10,8), %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm3, %ymm3
    vdivpd  %ymm15, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0,  8(\dst,%r10,8)
    vmovupd %ymm3, 40(\dst,%r10,8)
    add     $8, %r10
    sub     $8, %r11
    cmp     $8, %r11
    jae     1b

2:
    cmp     $4, %r11
    jb      3f
    /* one 256-bit block */
    vmovupd   (\src,%r10,8), %ymm0
    vmovupd  8(\src,%r10,8), %ymm1
    vmovupd 16(\src,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(\dst,%r10,8)
    add     $4, %r10
    sub     $4, %r11

3:
    test    %r11, %r11
    jz      5f
    /* scalar tail */
4:
    vmovsd    (\src,%r10,8), %xmm0
    vaddsd   8(\src,%r10,8), %xmm0, %xmm0
    vaddsd  16(\src,%r10,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(\dst,%r10,8)
    add     $1, %r10
    sub     $1, %r11
    jnz     4b
5:
.endm

jacobi1d:
    /* count = n - 2 interior points */
    mov     %rsi, %r8
    sub     $2, %r8
    jle     .Ldone                  /* n >= 3, so normally count >= 1 */

    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd .LC3(%rip), %ymm15 /* { 3.0, 3.0, 3.0, 3.0 } */

.Ltloop:
    STENCIL %rdx, %rcx              /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
    STENCIL %rcx, %rdx              /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
    sub     $1, %rdi
    jnz     .Ltloop

    vzeroupper
.Ldone:
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
