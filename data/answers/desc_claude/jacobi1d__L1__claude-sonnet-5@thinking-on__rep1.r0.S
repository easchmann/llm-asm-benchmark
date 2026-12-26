/* x86-64 AT&T syntax, SysV ABI, GNU as
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * repeat tsteps times:
 *     for i in [1, n-2]: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
 *     for i in [1, n-2]: A[i] = (B[i-1]+B[i]+B[i+1]) / 3
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

    .section .rodata
    .align 32
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d,@function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone

    /* r8  = limit      = n - 1   (exclusive upper bound for index i)
     * r9  = vector_end = limit - 4 (last starting index for a full
     *                               4-wide vector group)
     */
    leaq    -1(%rsi), %r8
    leaq    -4(%r8), %r9

    vbroadcastsd .LC3(%rip), %ymm4   /* ymm4 = {3.0,3.0,3.0,3.0} */

.Louter:
    /* ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ---- */
    movq    $1, %rax
.Lp1_vec:
    cmpq    %r9, %rax
    jg      .Lp1_scalar
    leaq    -8(%rdx,%rax,8), %r10
    vmovupd (%r10), %ymm1
    vmovupd 8(%r10), %ymm2
    vmovupd 16(%r10), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    leaq    (%rcx,%rax,8), %r10
    vmovupd %ymm0, (%r10)
    addq    $4, %rax
    jmp     .Lp1_vec
.Lp1_scalar:
    cmpq    %r8, %rax
    jge     .Lp2
    movsd   -8(%rdx,%rax,8), %xmm1
    addsd   (%rdx,%rax,8), %xmm1
    addsd   8(%rdx,%rax,8), %xmm1
    divsd   %xmm4, %xmm1
    movsd   %xmm1, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lp1_scalar

.Lp2:
    /* ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ---- */
    movq    $1, %rax
.Lp2_vec:
    cmpq    %r9, %rax
    jg      .Lp2_scalar
    leaq    -8(%rcx,%rax,8), %r10
    vmovupd (%r10), %ymm1
    vmovupd 8(%r10), %ymm2
    vmovupd 16(%r10), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    leaq    (%rdx,%rax,8), %r10
    vmovupd %ymm0, (%r10)
    addq    $4, %rax
    jmp     .Lp2_vec
.Lp2_scalar:
    cmpq    %r8, %rax
    jge     .Lnext
    movsd   -8(%rcx,%rax,8), %xmm1
    addsd   (%rcx,%rax,8), %xmm1
    addsd   8(%rcx,%rax,8), %xmm1
    divsd   %xmm4, %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    addq    $1, %rax
    jmp     .Lp2_scalar

.Lnext:
    decq    %rdi
    jnz     .Louter

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
