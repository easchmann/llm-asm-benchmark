/* jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *     for i = 1 .. n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Vectorised with AVX (4 doubles / ymm).  Only caller saved registers are
 * used, so no prologue/epilogue bookkeeping is needed.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    vbroadcastsd .LC0(%rip), %ymm15        /* 3.0 in all four lanes */

.Louter:
    /* ---------- phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---------- */
    movq    %rsi, %r8
    subq    $2, %r8                        /* r8 = n-2 = #entries updated */
    movq    %r8, %r10
    shrq    $3, %r10
    shlq    $6, %r10                       /* bytes driven by 8-wide loop */
    xorl    %r9d, %r9d                     /* r9 = byte offset, starts at 0 */
    testq   %r10, %r10
    jz      .Lsc1
    .p2align 4
.Lvec1:
    vmovupd (%rdx,%r9), %ymm0              /* A[k   .. k+3] */
    vmovupd 8(%rdx,%r9), %ymm1             /* A[k+1 .. k+4] */
    vmovupd 16(%rdx,%r9), %ymm2            /* A[k+2 .. k+5] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%r9)             /* B[k+1 .. k+4] */

    vmovupd 32(%rdx,%r9), %ymm3            /* A[k+4 .. k+7] */
    vmovupd 40(%rdx,%r9), %ymm4            /* A[k+5 .. k+8] */
    vmovupd 48(%rdx,%r9), %ymm5            /* A[k+6 .. k+9] */
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3
    vdivpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, 40(%rcx,%r9)            /* B[k+5 .. k+8] */

    addq    $64, %r9
    cmpq    %r10, %r9
    jb      .Lvec1

.Lsc1:
    shrq    $3, %r9                        /* index of first scalar element */
    cmpq    %r8, %r9
    jge     .Lphase2
    .p2align 4
.Lsc1loop:
    vmovsd  (%rdx,%r9,8), %xmm0
    vaddsd  8(%rdx,%r9,8), %xmm0, %xmm0
    vaddsd  16(%rdx,%r9,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%r9,8)
    incq    %r9
    cmpq    %r8, %r9
    jl      .Lsc1loop

.Lphase2:
    /* ---------- phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------- */
    movq    %rsi, %r8
    subq    $2, %r8
    movq    %r8, %r10
    shrq    $3, %r10
    shlq    $6, %r10
    xorl    %r9d, %r9d
    testq   %r10, %r10
    jz      .Lsc2
    .p2align 4
.Lvec2:
    vmovupd (%rcx,%r9), %ymm0              /* B[k   .. k+3] */
    vmovupd 8(%rcx,%r9), %ymm1             /* B[k+1 .. k+4] */
    vmovupd 16(%rcx,%r9), %ymm2            /* B[k+2 .. k+5] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r9)             /* A[k+1 .. k+4] */

    vmovupd 32(%rcx,%r9), %ymm3            /* B[k+4 .. k+7] */
    vmovupd 40(%rcx,%r9), %ymm4            /* B[k+5 .. k+8] */
    vmovupd 48(%rcx,%r9), %ymm5            /* B[k+6 .. k+9] */
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3
    vdivpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, 40(%rdx,%r9)            /* A[k+5 .. k+8] */

    addq    $64, %r9
    cmpq    %r10, %r9
    jb      .Lvec2

.Lsc2:
    shrq    $3, %r9
    cmpq    %r8, %r9
    jge     .Lnext
    .p2align 4
.Lsc2loop:
    vmovsd  (%rcx,%r9,8), %xmm0
    vaddsd  8(%rcx,%r9,8), %xmm0, %xmm0
    vaddsd  16(%rcx,%r9,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%r9,8)
    incq    %r9
    cmpq    %r8, %r9
    jl      .Lsc2loop

.Lnext:
    decq    %rdi
    jnz     .Louter

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

    .section .note.GNU-stack,"",@progbits
