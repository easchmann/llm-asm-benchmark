/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Per time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2
 *
 * Boundaries (index 0 and n-1) are never written.
 * AVX 4-wide vectorized body + scalar remainder.
 * Addition order matches the C left-to-right evaluation, and /3 is a
 * real IEEE division, so results are bit-identical to the scalar loop.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    vbroadcastsd .LCthree(%rip), %ymm7  /* ymm7 = {3.0, 3.0, 3.0, 3.0} */
    leaq    -4(%rsi), %r9               /* vector bound: i < n-4  (i+3 <= n-2) */
    leaq    -1(%rsi), %r10              /* scalar bound: i < n-1  (i <= n-2)   */

    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Ltstep:
    movl    $1, %eax                    /* i = 1 */

    /* ---- sweep 1: B[1..n-2] <- (A[i-1]+A[i]+A[i+1]) / 3 ---- */
    .p2align 4
.LvecB:
    cmpq    %r9, %rax
    jge     .LtailB
    vmovupd -8(%rdx,%rax,8), %ymm0      /* A[i-1..i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0 /* + A[i..i+3]   */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0/* + A[i+1..i+4] */
    vdivpd  %ymm7, %ymm0, %ymm0         /* / 3.0          */
    vmovupd %ymm0, (%rcx,%rax,8)        /* B[i..i+3]      */
    addq    $4, %rax
    jmp     .LvecB
.LtailB:
    cmpq    %r10, %rax
    jge     .LsweepA
    vmovsd  -8(%rdx,%rax,8), %xmm0      /* A[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 /* + A[i]   */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0/* + A[i+1] */
    vdivsd  %xmm7, %xmm0, %xmm0         /* / 3.0    */
    vmovsd  %xmm0, (%rcx,%rax,8)        /* B[i]     */
    addq    $1, %rax
    jmp     .LtailB

    /* ---- sweep 2: A[1..n-2] <- (B[i-1]+B[i]+B[i+1]) / 3 ---- */
.LsweepA:
    movl    $1, %eax                    /* i = 1 */
    .p2align 4
.LvecA:
    cmpq    %r9, %rax
    jge     .LtailA
    vmovupd -8(%rcx,%rax,8), %ymm0      /* B[i-1..i+2] */
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0 /* + B[i..i+3]   */
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0/* + B[i+1..i+4] */
    vdivpd  %ymm7, %ymm0, %ymm0         /* / 3.0          */
    vmovupd %ymm0, (%rdx,%rax,8)        /* A[i..i+3]      */
    addq    $4, %rax
    jmp     .LvecA
.LtailA:
    cmpq    %r10, %rax
    jge     .Lnext
    vmovsd  -8(%rcx,%rax,8), %xmm0      /* B[i-1] */
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0 /* + B[i]   */
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0/* + B[i+1] */
    vdivsd  %xmm7, %xmm0, %xmm0         /* / 3.0    */
    vmovsd  %xmm0, (%rdx,%rax,8)        /* A[i]     */
    addq    $1, %rax
    jmp     .LtailA

.Lnext:
    decq    %rdi
    jg      .Ltstep

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LCthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
