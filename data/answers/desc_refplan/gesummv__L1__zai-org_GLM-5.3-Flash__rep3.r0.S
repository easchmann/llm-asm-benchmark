    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n     -> rdi        alpha -> xmm0
#   A     -> rsi        beta  -> xmm1
#   B     -> rdx
#   tmp   -> rcx
#   x     -> r8
#   y     -> r9
#
# Register usage:
#   rdi : rows remaining (row counter)
#   rsi : current row of A (advances by 8*n bytes)
#   rdx : current row of B (advances by 8*n bytes)
#   rcx : tmp pointer (advances 8 bytes per row)
#   r8  : x base pointer (fixed)
#   r9  : y pointer (advances 8 bytes per row)
#   r10 : 8*n  (row stride in bytes)
#   r11 : column index j
#   rax : n & ~3 for vector part, then n for scalar tail
#   ymm2/ymm3 : accumulators for A and B products
#   ymm4/ymm5 : temporaries (also xmm4/xmm5 for scalar tail)
#   xmm0/xmm1 are kept unchanged until the final combine.

gesummv:
    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = 8*n (row stride in bytes) */
    movq    %rdi, %rax
    andq    $-4, %rax               /* rax = n & ~3 (vector column limit) */

.Lrow_loop:
    /* tmp_acc = sum_j A[i][j]*x[j]; y_part = sum_j B[i][j]*x[j] */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %r11d, %r11d            /* j = 0 */

.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4     /* x[j..j+3] (unaligned load) */
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     /* accA += Arow * x */
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3     /* accB += Brow * x */
    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    /* horizontal reduction of accA (ymm2 -> xmm2) */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* horizontal reduction of accB (ymm3 -> xmm3) */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    movq    %r10, %rax
    shrq    $3, %rax                /* rax = n (limit for scalar tail) */

.Ltail_loop:
    cmpq    %rax, %r11
    jae     .Ltail_done
    vmovsd  (%r8,%r11,8), %xmm4     /* x[j] */
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     /* accA += A[i][j]*x[j] */
    vmovsd  (%r8,%r11,8), %xmm4     /* x[j] */
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3     /* accB += B[i][j]*x[j] */
    incq    %r11
    jmp     .Ltail_loop

.Ltail_done:
    /* tmp[i] = accA */
    vmovsd  %xmm2, (%rcx)

    /* y[i] = alpha*accA + beta*accB */
    vmulsd  %xmm2, %xmm0, %xmm4     /* alpha * tmp_sum */
    vmulsd  %xmm3, %xmm1, %xmm5     /* beta  * B_sum   */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    /* advance row pointers, tmp and y */
    addq    %r10, %rsi
    addq    %r10, %rdx
    addq    $8, %rcx
    addq    $8, %r9

    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size   gesummv, .-gesummv
