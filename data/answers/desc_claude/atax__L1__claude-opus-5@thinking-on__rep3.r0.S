/* atax: y = A^T * (A * x)
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n row-major, x/y have n elements, tmp has m elements.
 *
 * Uses AVX (no FMA, no AVX-512).  All vector accesses are unaligned-safe.
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi              /* m <= 0 ? */
    jle     .Ldone
    testq   %rsi, %rsi              /* n <= 0 ? */
    jle     .Ldone

    movq    %rsi, %r10
    andq    $-4, %r10               /* r10 = n & ~3  */
    movq    %rsi, %r13
    andq    $-8, %r13               /* r13 = n & ~7  */
    movq    %rsi, %r12
    shlq    $3, %r12                /* r12 = row stride in bytes = n*8 */

/* ---------------- y[0..n-1] = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %r10, %r10
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %rsi, %rax
    jae     .Lzero_done
.Lzero_s:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lzero_s
.Lzero_done:

/* ---------------- row loop ---------------- */
    xorq    %r11, %r11              /* i = 0 */
    movq    %rdx, %rbx              /* row pointer = A + i*n */

.Lrow:
/* ---- tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax

    testq   %r13, %r13
    jz      .Ldot_v4
.Ldot_v8:
    vmovupd (%rbx,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd 32(%rbx,%rax,8), %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %r13, %rax
    jb      .Ldot_v8
.Ldot_v4:
    vaddpd  %ymm2, %ymm1, %ymm1
    cmpq    %r10, %rax              /* at most one more block of 4 */
    jae     .Ldot_hsum
    vmovupd (%rbx,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    cmpq    %rsi, %rax
    jae     .Ldot_end
.Ldot_s:
    vmovsd  (%rbx,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ldot_s
.Ldot_end:
    vmovsd  %xmm1, (%r9,%r11,8)     /* tmp[i] */
    vbroadcastsd %xmm1, %ymm0       /* ymm0 = tmp[i] broadcast */

/* ---- y[j] += A[i][j] * tmp[i] ---- */
    xorq    %rax, %rax
    testq   %r13, %r13
    jz      .Lax_v4
.Lax_v8:
    vmovupd (%rbx,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    vmovupd 32(%rbx,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  32(%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, 32(%r8,%rax,8)
    addq    $8, %rax
    cmpq    %r13, %rax
    jb      .Lax_v8
.Lax_v4:
    cmpq    %r10, %rax              /* at most one more block of 4 */
    jae     .Lax_tail
    vmovupd (%rbx,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
.Lax_tail:
    cmpq    %rsi, %rax
    jae     .Lax_end
.Lax_s:
    vmovsd  (%rbx,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lax_s
.Lax_end:

    addq    %r12, %rbx              /* next row */
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lrow

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
