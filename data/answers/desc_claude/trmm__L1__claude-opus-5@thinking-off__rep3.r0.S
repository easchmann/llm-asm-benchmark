/* call-id: 779017
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A (m x m), rcx = B (m x n)
 *
 * Computes, for i = 0 .. m-1 (increasing):
 *     for j = 0 .. n-1:
 *         B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])
 *
 * Implemented as, for each row i in increasing order:
 *     for k = i+1 .. m-1:   B[i][:] += A[k][i] * B[k][:]   (axpy)
 *     B[i][:] *= alpha                                      (scale)
 *
 * This is valid in place: when row i is processed every row k > i still
 * holds its original value, because rows are finalized in increasing
 * order of i.
 *
 * Only A[k][i] with k > i is ever read; the diagonal and upper part of A
 * are never touched (the unit diagonal is accounted for by starting the
 * accumulation from B[i][j] itself).
 *
 * Uses AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi              /* m <= 0 ? */
    jle     .Ldone
    testq   %rsi, %rsi              /* n <= 0 ? */
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha x4 */

    movq    %rsi, %r8
    shlq    $3, %r8                 /* r8 = n*8  : B row stride (bytes) */
    movq    %rdi, %r9
    shlq    $3, %r9                 /* r9 = m*8  : A row stride (bytes) */

    xorq    %r10, %r10              /* r10 = i = 0 */
    movq    %rcx, %r11              /* r11 = &B[i][0] */
    leaq    (%rdx,%r9), %r12        /* r12 = &A[i+1][i] = A + m*8 */

/* ---------------- outer loop over rows i ---------------- */
.Louter:
    movq    %rdi, %r13
    subq    %r10, %r13
    decq    %r13                    /* r13 = m-1-i = number of k values */
    jle     .Lscale

    movq    %r12, %r14              /* r14 = &A[k][i], k = i+1 */
    leaq    (%r11,%r8), %r15        /* r15 = &B[k][0], k = i+1 */

/* ------------- loop over k: B[i][:] += A[k][i]*B[k][:] ------------- */
.Lkloop:
    vbroadcastsd (%r14), %ymm14     /* ymm14 = A[k][i] x4 */

    movq    %rsi, %rbx              /* elements remaining */
    xorq    %rax, %rax              /* byte offset */

    subq    $16, %rbx
    jb      .Lax_tail
.Lax16:
    vmovupd (%r15,%rax), %ymm0
    vmovupd 32(%r15,%rax), %ymm1
    vmovupd 64(%r15,%rax), %ymm2
    vmovupd 96(%r15,%rax), %ymm3
    vmulpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  (%r11,%rax), %ymm0, %ymm0
    vaddpd  32(%r11,%rax), %ymm1, %ymm1
    vaddpd  64(%r11,%rax), %ymm2, %ymm2
    vaddpd  96(%r11,%rax), %ymm3, %ymm3
    vmovupd %ymm0, (%r11,%rax)
    vmovupd %ymm1, 32(%r11,%rax)
    vmovupd %ymm2, 64(%r11,%rax)
    vmovupd %ymm3, 96(%r11,%rax)
    addq    $128, %rax
    subq    $16, %rbx
    jae     .Lax16
.Lax_tail:
    addq    $16, %rbx               /* rbx in [0,15] */

    testb   $8, %bl
    jz      .Lax4
    vmovupd (%r15,%rax), %ymm0
    vmovupd 32(%r15,%rax), %ymm1
    vmulpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  (%r11,%rax), %ymm0, %ymm0
    vaddpd  32(%r11,%rax), %ymm1, %ymm1
    vmovupd %ymm0, (%r11,%rax)
    vmovupd %ymm1, 32(%r11,%rax)
    addq    $64, %rax
.Lax4:
    testb   $4, %bl
    jz      .Lax2
    vmovupd (%r15,%rax), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vaddpd  (%r11,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)
    addq    $32, %rax
.Lax2:
    testb   $2, %bl
    jz      .Lax1
    vmovupd (%r15,%rax), %xmm0
    vmulpd  %xmm14, %xmm0, %xmm0
    vaddpd  (%r11,%rax), %xmm0, %xmm0
    vmovupd %xmm0, (%r11,%rax)
    addq    $16, %rax
.Lax1:
    testb   $1, %bl
    jz      .Lax_done
    vmovsd  (%r15,%rax), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  (%r11,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax)
.Lax_done:
    addq    %r9, %r14               /* next A row */
    addq    %r8, %r15               /* next B row */
    decq    %r13
    jnz     .Lkloop

/* ---------------- scale row i by alpha ---------------- */
.Lscale:
    movq    %rsi, %rbx
    xorq    %rax, %rax

    subq    $16, %rbx
    jb      .Lsc_tail
.Lsc16:
    vmulpd  (%r11,%rax), %ymm15, %ymm0
    vmulpd  32(%r11,%rax), %ymm15, %ymm1
    vmulpd  64(%r11,%rax), %ymm15, %ymm2
    vmulpd  96(%r11,%rax), %ymm15, %ymm3
    vmovupd %ymm0, (%r11,%rax)
    vmovupd %ymm1, 32(%r11,%rax)
    vmovupd %ymm2, 64(%r11,%rax)
    vmovupd %ymm3, 96(%r11,%rax)
    addq    $128, %rax
    subq    $16, %rbx
    jae     .Lsc16
.Lsc_tail:
    addq    $16, %rbx

    testb   $8, %bl
    jz      .Lsc4
    vmulpd  (%r11,%rax), %ymm15, %ymm0
    vmulpd  32(%r11,%rax), %ymm15, %ymm1
    vmovupd %ymm0, (%r11,%rax)
    vmovupd %ymm1, 32(%r11,%rax)
    addq    $64, %rax
.Lsc4:
    testb   $4, %bl
    jz      .Lsc2
    vmulpd  (%r11,%rax), %ymm15, %ymm0
    vmovupd %ymm0, (%r11,%rax)
    addq    $32, %rax
.Lsc2:
    testb   $2, %bl
    jz      .Lsc1
    vmulpd  (%r11,%rax), %xmm15, %xmm0
    vmovupd %xmm0, (%r11,%rax)
    addq    $16, %rax
.Lsc1:
    testb   $1, %bl
    jz      .Lsc_done
    vmulsd  (%r11,%rax), %xmm15, %xmm0
    vmovsd  %xmm0, (%r11,%rax)
.Lsc_done:

    addq    %r8, %r11               /* &B[i+1][0] */
    addq    %r9, %r12               /* &A[i+2][i+1] = prev + (m+1)*8 */
    addq    $8, %r12
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
