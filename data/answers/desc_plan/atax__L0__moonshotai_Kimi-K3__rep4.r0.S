/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64 argument registers:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Implementation: 4-wide AVX dot product per row into tmp[i], then a
 * rank-1 update y += A[i*n..] * tmp[i].  Scalar tails cover n % 4.
 * Only unaligned accesses; only caller-saved registers; no calls.
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    leaq    (,%rsi,8), %r11        # r11 = row stride in bytes = 8*n
    movq    %rsi, %rax
    subq    $3, %rax               # rax = n - 3: vector loop runs while j < n-3
    xorl    %r10d, %r10d           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    /* ---- y[0 .. n) = 0.0 ---- */
.Lzero_vec:
    cmpq    %rax, %r10             # while (j < n - 3)
    jge     .Lzero_scalar
    vmovupd %ymm0, (%r8,%r10,8)    # y[j .. j+3] = 0
    addq    $4, %r10
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %rsi, %r10             # while (j < n)
    jge     .Louter
    vmovsd  %xmm0, (%r8,%r10,8)    # y[j] = 0
    addq    $1, %r10
    jmp     .Lzero_scalar

    /* ---- outer loop: one iteration per row, rdi counts down (m >= 1) ---- */
.Louter:
    /* dot product: tmp[i] = sum_j A[i*n+j] * x[j] */
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator
    xorl    %r10d, %r10d           # j = 0
.Ldot_vec:
    cmpq    %rax, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1   # A[i*n+j .. i*n+j+3]
    vmovupd (%rcx,%r10,8), %ymm2   # x[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_reduce:
    /* horizontal sum of ymm0 into xmm0 (safe if vector loop never ran) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # fold high 128 into low
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # lane0 = full sum
.Ldot_scalar:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1   # A[i*n+j]
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  %xmm0, (%r9)           # tmp[i] = dot product
    vbroadcastsd %xmm0, %ymm3      # splat tmp[i]

    /* rank-1 update: y[j] += A[i*n+j] * tmp[i] */
    xorl    %r10d, %r10d           # j = 0
.Ly_vec:
    cmpq    %rax, %r10
    jge     .Ly_scalar
    vmovupd (%rdx,%r10,8), %ymm1   # A[i*n+j .. i*n+j+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r8,%r10,8), %ymm1, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)    # y[j .. j+3] += A * tmp[i]
    addq    $4, %r10
    jmp     .Ly_vec
.Ly_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)    # y[j] += A[i*n+j] * tmp[i]
    addq    $1, %r10
    jmp     .Ly_scalar

.Lrow_next:
    addq    %r11, %rdx             # advance A to next row
    addq    $8, %r9                # advance tmp slot
    decq    %rdi
    jnz     .Louter

    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
