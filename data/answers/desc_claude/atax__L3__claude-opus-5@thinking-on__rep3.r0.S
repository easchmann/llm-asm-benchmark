/* call-id: 033190 */
/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
 *
 *   tmp[i] = sum_j A[i*n+j] * x[j]        (i = 0..m-1)
 *   y[j]   = sum_i A[i*n+j] * tmp[i]      (j = 0..n-1)
 *
 * Implemented as a single pass over A:
 *   y[] = 0
 *   for i in 0..m-1:
 *       d    = dot(A_row_i, x)        /* == tmp[i] */
 *       y[] += d * A_row_i            /* rank-1 style update */
 *
 * Arguments: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp (unused)
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rsi, %r10
    andq    $-8, %r10               /* r10 = n & ~7  */
    movq    %rsi, %r13
    andq    $-4, %r13               /* r13 = n & ~3  */

/* ---------------- y[0..n-1] = 0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0     /* VEX form zeroes the full ymm0 */
    xorq    %rax, %rax
    cmpq    %r13, %rax
    jge     .Lzero_tail
.Lzero4:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lzero4
.Lzero_tail:
    cmpq    %rsi, %rax
    jge     .Lzero_done
.Lzero1:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lzero1
.Lzero_done:

    movq    %rdx, %r11              /* r11 = current row pointer */
    movq    %rdi, %r12              /* r12 = remaining row count */

/* ======================= row loop ======================= */
.Lrow:
/* ---- phase 1: d = dot(row, x) ---- */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    xorq    %rax, %rax
    cmpq    %r10, %rax
    jge     .Ldot4
.Ldot8:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %r10, %rax
    jl      .Ldot8
.Ldot4:
    vaddpd  %ymm2, %ymm1, %ymm1
    cmpq    %r13, %rax
    jge     .Ldot_hsum
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = partial dot */

    cmpq    %rsi, %rax
    jge     .Ldot_done
.Ldot1:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ldot1
.Ldot_done:

/* ---- phase 2: y += d * row ---- */
    vbroadcastsd %xmm0, %ymm0       /* AVX2 register broadcast */
    xorq    %rax, %rax
    cmpq    %r10, %rax
    jge     .Lax4
.Lax8:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vaddpd  32(%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm3, (%r8,%rax,8)
    vmovupd %ymm4, 32(%r8,%rax,8)
    addq    $8, %rax
    cmpq    %r10, %rax
    jl      .Lax8
.Lax4:
    cmpq    %r13, %rax
    jge     .Lax_tail
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
.Lax_tail:
    cmpq    %rsi, %rax
    jge     .Lax_done
.Lax1:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lax1
.Lax_done:

    leaq    (%r11,%rsi,8), %r11     /* advance to next row */
    decq    %r12
    jnz     .Lrow

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
