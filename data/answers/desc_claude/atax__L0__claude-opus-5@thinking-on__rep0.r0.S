/* atax: y = A^T * (A * x)
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * x86-64 System V, AT&T syntax, AVX/AVX2 (no AVX-512, no FMA).
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* r10 = n & ~7  (8-wide trip count)
       rbx = n & ~3  (4-wide trip count) */
    movq    %rsi, %r10
    andq    $-8, %r10
    movq    %rsi, %rbx
    andq    $-4, %rbx

/* ---------------- y[0..n-1] = 0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.Lzero4:
    cmpq    %rbx, %rax
    jge     .Lzero1
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero4
.Lzero1:
    cmpq    %rsi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    addq    $1, %rax
    jmp     .Lzero1
.Lzero_done:

/* ---------------- row loop ---------------- */
    movq    %rdx, %r12          /* row pointer = &A[i*n] */
    movq    %rdi, %r13          /* remaining rows        */

.Lrow:
    /* ---- tmp[i] = dot(A[i][:], x[:]) ---- */
    vxorpd  %xmm1, %xmm1, %xmm1     /* acc0 (zeroes full ymm1) */
    vxorpd  %xmm2, %xmm2, %xmm2     /* acc1 */
    xorq    %rax, %rax

.Ldot8:
    cmpq    %r10, %rax
    jge     .Ldot4
    vmovupd (%r12,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd 32(%r12,%rax,8), %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    jmp     .Ldot8

.Ldot4:                              /* executes at most once */
    cmpq    %rbx, %rax
    jge     .Ldot_hsum
    vmovupd (%r12,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax

.Ldot_hsum:
    vaddpd       %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vunpckhpd    %xmm1, %xmm1, %xmm2
    vaddsd       %xmm2, %xmm1, %xmm1

.Ldot1:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%r12,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $1, %rax
    jmp     .Ldot1

.Ldot_done:
    vmovsd      %xmm1, (%r9)         /* tmp[i] = dot */
    vbroadcastsd (%r9), %ymm1        /* ymm1 = {dot,dot,dot,dot} */

    /* ---- y[j] += A[i][j] * tmp[i] ---- */
    xorq    %rax, %rax
.Lupd8:
    cmpq    %r10, %rax
    jge     .Lupd4
    vmovupd (%r12,%rax,8), %ymm3
    vmovupd 32(%r12,%rax,8), %ymm4
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vaddpd  32(%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm3, (%r8,%rax,8)
    vmovupd %ymm4, 32(%r8,%rax,8)
    addq    $8, %rax
    jmp     .Lupd8

.Lupd4:                              /* executes at most once */
    cmpq    %rbx, %rax
    jge     .Lupd1
    vmovupd (%r12,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax

.Lupd1:
    cmpq    %rsi, %rax
    jge     .Lupd_done
    vmovsd  (%r12,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    addq    $1, %rax
    jmp     .Lupd1

.Lupd_done:
    leaq    (%r12,%rsi,8), %r12      /* next row */
    addq    $8, %r9                  /* next tmp slot */
    decq    %r13
    jnz     .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
