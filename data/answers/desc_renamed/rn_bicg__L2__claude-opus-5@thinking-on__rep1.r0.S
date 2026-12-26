/* call-id: 164785
 *
 * void fwd_bwd_apply(const double *w, double *g, const double *M, long cols,
 *                    double *h, const double *z, long rows)
 *
 *   g = M * w        (g has `rows` elements)
 *   h = M^T * z      (h has `cols` elements)
 *
 * M is rows x cols, column-major: M(i,j) = M[j*rows + i].
 *
 * Register assignment on entry (System V AMD64):
 *   rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z, 8(%rsp) = rows
 *
 * Strategy: one pass over the columns of M.  Each column is contiguous, so
 * for column j we simultaneously do
 *      g      += w[j] * col_j      (an AXPY over g)
 *      h[j]    = dot(col_j, z)     (a reduction)
 * which touches each element of M exactly once.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text
    .globl  fwd_bwd_apply
    .type   fwd_bwd_apply, @function
fwd_bwd_apply:
    pushq   %rbx
    movq    16(%rsp), %r10          /* r10 = rows */

    /* ---------------- g[0..rows-1] = 0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0     /* clears all 256 bits of ymm0 */
    xorl    %eax, %eax
    leaq    -3(%r10), %rbx          /* rbx = rows - 3 */
.Lzero4:
    cmpq    %rbx, %rax
    jge     .Lzero1
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lzero4
.Lzero1:
    cmpq    %r10, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lzero1
.Lzero_done:

    /* ---------------- loop bounds ---------------- */
    movq    %rcx, %rax
    imulq   %r10, %rax              /* rax = cols*rows */
    leaq    (%rdx,%rax,8), %r11     /* r11 = one past last element of M */
    leaq    -7(%r10), %rcx          /* rcx = rows - 7  (rbx = rows - 3) */

    /* ---------------- column loop (cols >= 1) ---------------- */
.Lcol:
    vbroadcastsd (%rdi), %ymm1      /* ymm1 = w[j] in all lanes */
    vxorpd  %xmm2, %xmm2, %xmm2     /* dot accumulator 0 (zeroes ymm2) */
    vxorpd  %xmm3, %xmm3, %xmm3     /* dot accumulator 1 */
    xorl    %eax, %eax              /* i = 0 */

    /* ---- 8 doubles per iteration ---- */
.Li8:
    cmpq    %rcx, %rax
    jge     .Li4
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd 32(%rdx,%rax,8), %ymm5

    vmulpd  %ymm1, %ymm4, %ymm6
    vaddpd  (%rsi,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rax,8)

    vmulpd  %ymm1, %ymm5, %ymm7
    vaddpd  32(%rsi,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, 32(%rsi,%rax,8)

    vmulpd  (%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  32(%r9,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $8, %rax
    jmp     .Li8

    /* ---- 4 doubles per iteration ---- */
.Li4:
    cmpq    %rbx, %rax
    jge     .Lreduce
    vmovupd (%rdx,%rax,8), %ymm4

    vmulpd  %ymm1, %ymm4, %ymm6
    vaddpd  (%rsi,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rax,8)

    vmulpd  (%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Li4

    /* ---- horizontal reduction of the dot accumulators ---- */
.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     /* xmm2 = partial dot (scalar) */

    /* ---- scalar tail (0..3 elements) ---- */
.Li1:
    cmpq    %r10, %rax
    jge     .Lcol_end
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm6
    vaddsd  (%rsi,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rax
    jmp     .Li1

.Lcol_end:
    vmovsd  %xmm2, (%r8)            /* h[j] = dot(col_j, z) */
    addq    $8, %rdi                /* ++w */
    addq    $8, %r8                 /* ++h */
    leaq    (%rdx,%r10,8), %rdx     /* next column of M */
    cmpq    %r11, %rdx
    jb      .Lcol

    vzeroupper
    popq    %rbx
    ret
    .size   fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
