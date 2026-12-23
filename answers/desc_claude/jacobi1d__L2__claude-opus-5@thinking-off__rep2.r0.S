    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for t in 0..tsteps-1:
 *     for i in 1..n-2:  B[i] = (A[i-1]+A[i]+A[i+1])/3
 *     for i in 1..n-2:  A[i] = (B[i-1]+B[i]+B[i+1])/3
 *
 * Each sweep reads only the *other* array, so there is no loop-carried
 * dependence within a sweep and it vectorizes directly.  Summation order
 * is ((x[i-1] + x[i]) + x[i+1]) and the divide is a true division by 3.0,
 * matching the scalar reference bit for bit.
 */
jacobi1d:
    cmpq    $1, %rdi
    jl      .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rsi, %r8
    subq    $2, %r8                     /* r8 = interior count = n-2 */
    movq    %rdi, %r9                   /* r9 = remaining tsteps   */

    movq    $0x4008000000000000, %rax   /* 3.0 */
    vmovq   %rax, %xmm14
    vbroadcastsd %xmm14, %ymm15         /* ymm15 = {3,3,3,3} */

.Lstep:
/* ---------------- sweep 1: src = A (rdx), dst = B (rcx) ---------------- */
    movq    %rdx, %rdi
    movq    %rcx, %rsi
    movq    %r8,  %r10
    xorl    %r11d, %r11d

    cmpq    $16, %r10
    jb      .Lv1

/* unrolled by 16 (4 x ymm) */
.Lu1:
    vmovupd   (%rdi,%r11,8), %ymm0
    vmovupd  8(%rdi,%r11,8), %ymm1
    vmovupd 16(%rdi,%r11,8), %ymm2
    vmovupd 32(%rdi,%r11,8), %ymm3
    vmovupd 40(%rdi,%r11,8), %ymm4
    vmovupd 48(%rdi,%r11,8), %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm3, %ymm3
    vdivpd  %ymm15, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0,  8(%rsi,%r11,8)
    vmovupd %ymm3, 40(%rsi,%r11,8)

    vmovupd  64(%rdi,%r11,8), %ymm6
    vmovupd  72(%rdi,%r11,8), %ymm7
    vmovupd  80(%rdi,%r11,8), %ymm8
    vmovupd  96(%rdi,%r11,8), %ymm9
    vmovupd 104(%rdi,%r11,8), %ymm10
    vmovupd 112(%rdi,%r11,8), %ymm11
    vaddpd  %ymm7,  %ymm6, %ymm6
    vaddpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm8,  %ymm6, %ymm6
    vaddpd  %ymm11, %ymm9, %ymm9
    vdivpd  %ymm15, %ymm6, %ymm6
    vdivpd  %ymm15, %ymm9, %ymm9
    vmovupd %ymm6,  72(%rsi,%r11,8)
    vmovupd %ymm9, 104(%rsi,%r11,8)

    addq    $16, %r11
    subq    $16, %r10
    cmpq    $16, %r10
    jae     .Lu1

/* vector tail, 4 at a time */
.Lv1:
    cmpq    $4, %r10
    jb      .Ls1
.Lv1loop:
    vmovupd   (%rdi,%r11,8), %ymm0
    vmovupd  8(%rdi,%r11,8), %ymm1
    vmovupd 16(%rdi,%r11,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rsi,%r11,8)
    addq    $4, %r11
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .Lv1loop

/* scalar tail */
.Ls1:
    testq   %r10, %r10
    je      .Lsweep2
.Ls1loop:
    vmovsd    (%rdi,%r11,8), %xmm0
    vaddsd   8(%rdi,%r11,8), %xmm0, %xmm0
    vaddsd  16(%rdi,%r11,8), %xmm0, %xmm0
    vdivsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%r11,8)
    addq    $1, %r11
    subq    $1, %r10
    jne     .Ls1loop

/* ---------------- sweep 2: src = B (rcx), dst = A (rdx) ---------------- */
.Lsweep2:
    movq    %rcx, %rdi
    movq    %rdx, %rsi
    movq    %r8,  %r10
    xorl    %r11d, %r11d

    cmpq    $16, %r10
    jb      .Lv2

.Lu2:
    vmovupd   (%rdi,%r11,8), %ymm0
    vmovupd  8(%rdi,%r11,8), %ymm1
    vmovupd 16(%rdi,%r11,8), %ymm2
    vmovupd 32(%rdi,%r11,8), %ymm3
    vmovupd 40(%rdi,%r11,8), %ymm4
    vmovupd 48(%rdi,%r11,8), %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm3, %ymm3
    vdivpd  %ymm15, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0,  8(%rsi,%r11,8)
    vmovupd %ymm3, 40(%rsi,%r11,8)

    vmovupd  64(%rdi,%r11,8), %ymm6
    vmovupd  72(%rdi,%r11,8), %ymm7
    vmovupd  80(%rdi,%r11,8), %ymm8
    vmovupd  96(%rdi,%r11,8), %ymm9
    vmovupd 104(%rdi,%r11,8), %ymm10
    vmovupd 112(%rdi,%r11,8), %ymm11
    vaddpd  %ymm7,  %ymm6, %ymm6
    vaddpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm8,  %ymm6, %ymm6
    vaddpd  %ymm11, %ymm9, %ymm9
    vdivpd  %ymm15, %ymm6, %ymm6
    vdivpd  %ymm15, %ymm9, %ymm9
    vmovupd %ymm6,  72(%rsi,%r11,8)
    vmovupd %ymm9, 104(%rsi,%r11,8)

    addq    $16, %r11
    subq    $16, %r10
    cmpq    $16, %r10
    jae     .Lu2

.Lv2:
    cmpq    $4, %r10
    jb      .Ls2
.Lv2loop:
    vmovupd   (%rdi,%r11,8), %ymm0
    vmovupd  8(%rdi,%r11,8), %ymm1
    vmovupd 16(%rdi,%r11,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rsi,%r11,8)
    addq    $4, %r11
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .Lv2loop

.Ls2:
    testq   %r10, %r10
    je      .Lnext
.Ls2loop:
    vmovsd    (%rdi,%r11,8), %xmm0
    vaddsd   8(%rdi,%r11,8), %xmm0, %xmm0
    vaddsd  16(%rdi,%r11,8), %xmm0, %xmm0
    vdivsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%r11,8)
    addq    $1, %r11
    subq    $1, %r10
    jne     .Ls2loop

.Lnext:
    subq    $1, %r9
    jne     .Lstep

    vzeroupper
.Ldone:
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
