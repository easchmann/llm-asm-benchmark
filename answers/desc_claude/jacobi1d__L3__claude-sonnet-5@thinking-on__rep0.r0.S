/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 *
 * SysV x86-64 calling convention.
 */

    .section .rodata
    .align 8
jacobi_third:
    .double 0.3333333333333333

    .text
    .globl jacobi1d
    .type jacobi1d,@function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret
    cmpq    $3, %rsi
    jl      .Lret

    /* rsi becomes "limit" = n-2 = last valid interior index (inclusive) */
    subq    $2, %rsi

    vbroadcastsd jacobi_third(%rip), %ymm0

    movq    %rdi, %r8          /* r8 = remaining tsteps */

.Ltloop:
    /* ---------------- B[i] = (A[i-1]+A[i]+A[i+1]) / 3 , i = 1..limit ---------------- */
    movq    $1, %r9
.LvecB:
    movq    %r9, %r10
    addq    $3, %r10
    cmpq    %rsi, %r10
    jg      .LscalarB_start

    leaq    -8(%rdx,%r9,8), %r11
    vmovupd (%r11), %ymm1          /* A[i-1 .. i+2] */
    vmovupd 8(%r11), %ymm2         /* A[i   .. i+3] */
    vmovupd 16(%r11), %ymm3        /* A[i+1 .. i+4] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r9,8)

    addq    $4, %r9
    jmp     .LvecB

.LscalarB_start:
    cmpq    %rsi, %r9
    jg      .LendB
.LscalarB:
    movq    %r9, %r11
    decq    %r11
    movsd   (%rdx,%r11,8), %xmm1
    movsd   (%rdx,%r9,8), %xmm2
    addsd   %xmm2, %xmm1
    movq    %r9, %r11
    incq    %r11
    movsd   (%rdx,%r11,8), %xmm2
    addsd   %xmm2, %xmm1
    vmulsd  jacobi_third(%rip), %xmm1, %xmm1
    movsd   %xmm1, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rsi, %r9
    jle     .LscalarB
.LendB:

    /* ---------------- A[i] = (B[i-1]+B[i]+B[i+1]) / 3 , i = 1..limit ---------------- */
    movq    $1, %r9
.LvecA:
    movq    %r9, %r10
    addq    $3, %r10
    cmpq    %rsi, %r10
    jg      .LscalarA_start

    leaq    -8(%rcx,%r9,8), %r11
    vmovupd (%r11), %ymm1          /* B[i-1 .. i+2] */
    vmovupd 8(%r11), %ymm2         /* B[i   .. i+3] */
    vmovupd 16(%r11), %ymm3        /* B[i+1 .. i+4] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)

    addq    $4, %r9
    jmp     .LvecA

.LscalarA_start:
    cmpq    %rsi, %r9
    jg      .LendA
.LscalarA:
    movq    %r9, %r11
    decq    %r11
    movsd   (%rcx,%r11,8), %xmm1
    movsd   (%rcx,%r9,8), %xmm2
    addsd   %xmm2, %xmm1
    movq    %r9, %r11
    incq    %r11
    movsd   (%rcx,%r11,8), %xmm2
    addsd   %xmm2, %xmm1
    vmulsd  jacobi_third(%rip), %xmm1, %xmm1
    movsd   %xmm1, (%rdx,%r9,8)
    incq    %r9
    cmpq    %rsi, %r9
    jle     .LscalarA
.LendA:

    decq    %r8
    jnz     .Ltloop

    vzeroupper
.Lret:
    ret

    .size jacobi1d, .-jacobi1d
