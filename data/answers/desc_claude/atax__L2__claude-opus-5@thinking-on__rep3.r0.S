/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n, row-major.  x,y have n elements, tmp has m elements.
 *
 * Strategy: one pass over the rows of A.  For each row i we compute
 *   t = dot(A[i,:], x)   -> stored into tmp[i]
 *   y[:] += t * A[i,:]
 * The row stays hot in cache between the two sweeps.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    push    %r12
    push    %r13

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rsi, %r10
    and     $-4, %r10              /* n4 = n & ~3 */
    mov     %rsi, %r13
    and     $-8, %r13              /* n8 = n & ~7 */

/* ---------------- y[0..n-1] = 0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    test    %r10, %r10
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmp     %rsi, %rax
    jae     .Lrow_init
.Lzero_sc:
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lzero_sc

/* ---------------- loop over rows ---------------- */
.Lrow_init:
    mov     %rdx, %r11             /* row pointer = &A[i*n] */
    xor     %r12, %r12             /* i = 0 */

.Lrow:
/* ---- phase 1: t = dot(row, x) ---- */
    vxorpd  %xmm1, %xmm1, %xmm1    /* acc0 */
    vxorpd  %xmm2, %xmm2, %xmm2    /* acc1 */
    xor     %rax, %rax

    test    %r13, %r13
    jz      .Ldot_4
.Ldot_8:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $8, %rax
    cmp     %r13, %rax
    jb      .Ldot_8

.Ldot_4:
    cmp     %r10, %rax
    jae     .Ldot_hsum
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %rax

.Ldot_hsum:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    cmp     %rsi, %rax
    jae     .Ldot_done
.Ldot_sc:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    inc     %rax
    cmp     %rsi, %rax
    jb      .Ldot_sc

.Ldot_done:
    vmovsd      %xmm1, (%r9,%r12,8)        /* tmp[i] = t */
    vbroadcastsd %xmm1, %ymm0              /* ymm0 = t in all lanes */

/* ---- phase 2: y[:] += t * row[:] ---- */
    xor     %rax, %rax
    test    %r13, %r13
    jz      .Lax_4
.Lax_8:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vaddpd  32(%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm3, (%r8,%rax,8)
    vmovupd %ymm4, 32(%r8,%rax,8)
    add     $8, %rax
    cmp     %r13, %rax
    jb      .Lax_8

.Lax_4:
    cmp     %r10, %rax
    jae     .Lax_tail
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    add     $4, %rax

.Lax_tail:
    cmp     %rsi, %rax
    jae     .Lrow_next
.Lax_sc:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lax_sc

.Lrow_next:
    lea     (%r11,%rsi,8), %r11    /* next row */
    inc     %r12
    cmp     %rdi, %r12
    jb      .Lrow

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
