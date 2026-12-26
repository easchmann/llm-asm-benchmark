/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
 * }
 *
 * Strategy:
 *   interior length   m = n-2   (indices 1 .. n-2)
 *   vector blocks     nb = m / 4 = (n-2) >> 2      (4 outputs per block)
 *   block k writes indices i = 1+4k .. 4+4k and needs A[4k .. 4k+5],
 *   which is always inside [0, n-1] because 4*nb <= n-2.
 *   The remaining (n-2) mod 4 <= 3 elements are done with scalar SSE.
 *
 * The additions are performed in the same order as the C source
 * ((x0+x1)+x2) and a true division by 3.0 is used, so results are
 * bit-identical to the reference implementation.
 */

    .text
    .p2align 5

    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* guard: tsteps >= 1 and n >= 3 (given, but cheap to check) */
    cmpq    $1, %rdi
    jl      .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdx, %r10              /* r10 = A                          */
    movq    %rcx, %r11              /* r11 = B                          */
    movq    %rsi, %r9               /* r9  = n                          */
    movq    %rdi, %r8               /* r8  = tsteps                     */

    vbroadcastsd .Lthree(%rip), %ymm9   /* ymm9 = [3.0 3.0 3.0 3.0]     */

    .p2align 5
.Ltime:

    /* =================== B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0 ========== */
    leaq    -2(%r9), %rax
    shrq    $2, %rax                /* rax = nb = (n-2)/4               */
    movq    %rax, %rdi              /* rdi = nb (needed for tail index) */
    testq   %rax, %rax
    jz      .Lfwd_tail

    movq    %r10, %rdx              /* rdx = &A[4k]                     */
    leaq    8(%r11), %rsi           /* rsi = &B[4k+1]                   */
    movq    %rax, %rcx              /* block counter                    */

    .p2align 5
.Lfwd_vec:
    vmovupd (%rdx), %ymm0           /* A[4k+0 .. 4k+3]                  */
    vmovupd 8(%rdx), %ymm1          /* A[4k+1 .. 4k+4]                  */
    vmovupd 16(%rdx), %ymm2         /* A[4k+2 .. 4k+5]                  */
    vaddpd  %ymm1, %ymm0, %ymm0     /* (x0 + x1) per lane               */
    vaddpd  %ymm2, %ymm0, %ymm0     /* + x2 per lane                    */
    vdivpd  %ymm9, %ymm0, %ymm0     /* / 3.0                            */
    vmovupd %ymm0, (%rsi)           /* B[4k+1 .. 4k+4]                  */
    addq    $32, %rdx
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lfwd_vec

.Lfwd_tail:
    leaq    1(,%rdi,4), %rax        /* i = 4*nb + 1                     */
    leaq    -2(%r9), %rcx           /* last index = n-2                 */
    cmpq    %rcx, %rax
    jg      .Lfwd_end
.Lfwd_tail_loop:
    vmovsd  -8(%r10,%rax,8), %xmm0          /* A[i-1]                   */
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0     /* + A[i]                   */
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0    /* + A[i+1]                 */
    vdivsd  .Lthree(%rip), %xmm0, %xmm0     /* / 3.0                    */
    vmovsd  %xmm0, (%r11,%rax,8)            /* B[i]                     */
    incq    %rax
    cmpq    %rcx, %rax
    jle     .Lfwd_tail_loop
.Lfwd_end:

    /* =================== A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0 ========== */
    leaq    -2(%r9), %rax
    shrq    $2, %rax
    movq    %rax, %rdi
    testq   %rax, %rax
    jz      .Lback_tail

    movq    %r11, %rdx              /* rdx = &B[4k]                     */
    leaq    8(%r10), %rsi           /* rsi = &A[4k+1]                   */
    movq    %rax, %rcx

    .p2align 5
.Lback_vec:
    vmovupd (%rdx), %ymm0           /* B[4k+0 .. 4k+3]                  */
    vmovupd 8(%rdx), %ymm1          /* B[4k+1 .. 4k+4]                  */
    vmovupd 16(%rdx), %ymm2         /* B[4k+2 .. 4k+5]                  */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)           /* A[4k+1 .. 4k+4]                  */
    addq    $32, %rdx
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lback_vec

.Lback_tail:
    leaq    1(,%rdi,4), %rax        /* i = 4*nb + 1                     */
    leaq    -2(%r9), %rcx
    cmpq    %rcx, %rax
    jg      .Lback_end
.Lback_tail_loop:
    vmovsd  -8(%r11,%rax,8), %xmm0          /* B[i-1]                   */
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0     /* + B[i]                   */
    vaddsd  8(%r11,%rax,8), %xmm0, %xmm0    /* + B[i+1]                 */
    vdivsd  .Lthree(%rip), %xmm0, %xmm0     /* / 3.0                    */
    vmovsd  %xmm0, (%r10,%rax,8)            /* A[i]                     */
    incq    %rax
    cmpq    %rcx, %rax
    jle     .Lback_tail_loop
.Lback_end:

    decq    %r8
    jnz     .Ltime

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
