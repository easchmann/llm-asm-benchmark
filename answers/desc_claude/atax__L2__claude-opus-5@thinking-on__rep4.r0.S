/* atax: y = A^T (A x)
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *   A is m x n, row-major; x,y have n elements; tmp has m elements.
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Strategy: single pass over A (row-major, cache friendly).
 *   y[] = 0
 *   for i in 0..m-1:
 *       t = dot(A[i,:], x)        /* also stored into tmp[i] */
 *       y[:] += t * A[i,:]
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

/* ---------- y[0..n-1] = 0 ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
.Lzy4:
    lea     4(%rax), %r11
    cmp     %rsi, %r11
    jg      .Lzy1
    vmovupd %ymm0, (%r8,%rax,8)
    mov     %r11, %rax
    jmp     .Lzy4
.Lzy1:
    cmp     %rsi, %rax
    jge     .Lzyd
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzy1
.Lzyd:

/* ---------- loop bounds / strides ---------- */
    mov     %rsi, %r12          /* n16 = n & ~15 */
    and     $-16, %r12
    mov     %rsi, %r14          /* n4  = n & ~3  */
    and     $-4, %r14
    mov     %rsi, %r13          /* row stride in bytes = n*8 */
    shl     $3, %r13

    mov     %rdx, %r10          /* r10 = &A[i*n] */
    xor     %rbx, %rbx          /* i = 0 */

/* ================= per-row loop (m >= 1) ================= */
.Lrow:
/* ---- phase 1: t = dot(A[i,:], x) ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm8, %xmm8, %xmm8         /* scalar accumulator */
    xor     %rax, %rax

    test    %r12, %r12
    jz      .Ld4
.Ld16:
    vmovupd   (%r10,%rax,8), %ymm4
    vmovupd 32(%r10,%rax,8), %ymm5
    vmovupd 64(%r10,%rax,8), %ymm6
    vmovupd 96(%r10,%rax,8), %ymm7
    vmulpd    (%rcx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $16, %rax
    cmp     %r12, %rax
    jl      .Ld16
.Ld4:
    cmp     %r14, %rax
    jge     .Ld1
.Ld4l:
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r14, %rax
    jl      .Ld4l
.Ld1:
    cmp     %rsi, %rax
    jge     .Ldred
.Ld1l:
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  (%rcx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    inc     %rax
    cmp     %rsi, %rax
    jl      .Ld1l

.Ldred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm0, %xmm0         /* xmm0 = t */

    vmovsd  %xmm0, (%r9,%rbx,8)         /* tmp[i] = t */
    vbroadcastsd (%r9,%rbx,8), %ymm15   /* ymm15 = {t,t,t,t} (AVX1) */

/* ---- phase 2: y[:] += t * A[i,:] ---- */
    xor     %rax, %rax
    test    %r12, %r12
    jz      .La4
.La16:
    vmovupd   (%r10,%rax,8), %ymm4
    vmovupd 32(%r10,%rax,8), %ymm5
    vmovupd 64(%r10,%rax,8), %ymm6
    vmovupd 96(%r10,%rax,8), %ymm7
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd    (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  32(%r8,%rax,8), %ymm5, %ymm5
    vaddpd  64(%r8,%rax,8), %ymm6, %ymm6
    vaddpd  96(%r8,%rax,8), %ymm7, %ymm7
    vmovupd %ymm4,   (%r8,%rax,8)
    vmovupd %ymm5, 32(%r8,%rax,8)
    vmovupd %ymm6, 64(%r8,%rax,8)
    vmovupd %ymm7, 96(%r8,%rax,8)
    add     $16, %rax
    cmp     %r12, %rax
    jl      .La16
.La4:
    cmp     %r14, %rax
    jge     .La1
.La4l:
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r14, %rax
    jl      .La4l
.La1:
    cmp     %rsi, %rax
    jge     .Lanext
.La1l:
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .La1l

.Lanext:
    add     %r13, %r10                  /* next row of A */
    inc     %rbx
    cmp     %rdi, %rbx
    jl      .Lrow

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
