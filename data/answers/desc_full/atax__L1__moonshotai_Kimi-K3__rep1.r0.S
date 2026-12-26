/* atax.S
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64 argument registers:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Vectorized with AVX (4 doubles per ymm register); scalar code
 * handles the n % 4 remainder columns.  Uses only scratch registers
 * plus r12/r13, which are saved/restored.
 */

    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %r12
    pushq   %r13

    /* r10 = n rounded down to a multiple of 4 (vector trip count) */
    movq    %rsi, %r10
    andq    $-4, %r10

    /* ---------------- y[0..n) = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              /* j = 0 */
.Lzero_v:
    cmpq    %r10, %rax
    jae     .Lzero_s
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_v
.Lzero_s:
    cmpq    %rsi, %rax
    jae     .Lzero_done
    movq    $0, (%r8,%rax,8)        /* 0.0 */
    incq    %rax
    jmp     .Lzero_s
.Lzero_done:

    xorl    %r12d, %r12d            /* i = 0 */
    movq    %rdx, %r13              /* r13 = &A[i][0] */

.Lrow:
    cmpq    %rdi, %r12
    jae     .Lret

    /* -------- tmp[i] = sum_j A[i][j] * x[j] -------- */
    vxorpd  %ymm1, %ymm1, %ymm1     /* 4 partial sums */
    xorl    %eax, %eax              /* j = 0 */
.Ldot_v:
    cmpq    %r10, %rax
    jae     .Ldot_hsum
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Ldot_v
.Ldot_hsum:
    /* reduce ymm1 to a scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1     /* [d0+d2, d1+d3] */
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     /* d0+d1+d2+d3 */
.Ldot_s:
    cmpq    %rsi, %rax
    jae     .Ldot_done
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ldot_s
.Ldot_done:
    vmovsd  %xmm1, (%r9,%r12,8)     /* tmp[i] = sum */

    /* -------- y[j] += A[i][j] * tmp[i] -------- */
    vbroadcastsd %xmm1, %ymm3       /* ymm3 = tmp[i] in all lanes */
    xorl    %eax, %eax              /* j = 0 */
.Lupd_v:
    cmpq    %r10, %rax
    jae     .Lupd_s
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lupd_v
.Lupd_s:
    cmpq    %rsi, %rax
    jae     .Lupd_done
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupd_s
.Lupd_done:

    leaq    (%r13,%rsi,8), %r13     /* advance to next row: A[i+1] */
    incq    %r12
    jmp     .Lrow

.Lret:
    vzeroupper
    popq    %r13
    popq    %r12
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
