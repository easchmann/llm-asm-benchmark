/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L x, where L is n x n lower triangular (row-major, element (i,j)
 * at index i*n+j, only j <= i is meaningful).
 *
 * Strategy: row-wise dot products. For each row i of L we compute
 *     y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 * The useful part of each row is contiguous, so it is vectorized with
 * AVX+FMA: 4 accumulators over chunks of 4 doubles, plus a scalar
 * remainder loop (at most 3 elements). Full 4-double chunks never
 * read past the valid data since the chunk end is bounded by i+1 <= n.
 *
 * Register usage (System V: rdi=n, rsi=L, rdx=x, rcx=y):
 *   rax - pointer to current row of L
 *   r8  - i (row index)
 *   r9  - number of "full" elements (multiple of 4)
 *   r10 - count = i+1
 *   r11 - k (element offset within row)
 *   ymm0..ymm3 - vector accumulators
 *   xmm4 - scalar tail accumulator, xmm5/xmm6/xmm7 - temps
 */
    .text
    .globl trmv
    .p2align 4
trmv:
    mov     rax, rsi               /* rax = current row pointer = L */
    xor     r8d, r8d               /* i = 0 */

.Lrow_loop:
    lea     r10, [r8 + 1]          /* count = i + 1 elements in this row */
    mov     r9, r10
    and     r9, -4                 /* full = count & ~3 (multiple of 4) */

    vxorps  ymm0, ymm0, ymm0
    vxorps  ymm1, ymm1, ymm1
    vxorps  ymm2, ymm2, ymm2
    vxorps  ymm3, ymm3, ymm3
    vxorps  xmm4, xmm4, xmm4       /* scalar tail accumulator = 0 */

    xor     r11d, r11d             /* k = 0 */
    cmp     r11, r9
    jae     .Ltail

.Lvec_loop:
    vmovupd ymm5, [rax + r11*8]
    vfmadd231pd ymm0, ymm5, [rdx + r11*8]
    vmovupd ymm6, [rax + r11*8 + 32]
    vfmadd231pd ymm1, ymm6, [rdx + r11*8 + 32]
    vmovupd ymm7, [rax + r11*8 + 64]
    vfmadd231pd ymm2, ymm7, [rdx + r11*8 + 64]
    vmovupd ymm5, [rax + r11*8 + 96]
    vfmadd231pd ymm3, ymm5, [rdx + r11*8 + 96]
    add     r11, 16                /* k += 4 * 4 */
    cmp     r11, r9
    jb      .Lvec_loop

.Ltail:
    cmp     r9, r10                /* any remainder elements? */
    jae     .Lhsum
.Ltail_loop:
    vmovsd  xmm5, [rdx + r11*8]    /* xmm5 = x[k] */
    vfmadd231sd xmm4, xmm5, [rax + r11*8]  /* acc += x[k] * L[row + k] */
    inc     r11
    cmp     r11, r10
    jb      .Ltail_loop

.Lhsum:
    /* horizontal sum of the 4 vector accumulators */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3
    vextractf128 xmm1, ymm0, 1    /* xmm1 = high two lanes */
    vaddpd  xmm0, xmm0, xmm1      /* {l0+l2, l1+l3} */
    vhaddpd xmm0, xmm0, xmm0      /* all lanes = grand total */
    vaddsd  xmm0, xmm0, xmm4      /* add scalar tail */
    vmovsd  [rcx + r8*8], xmm0    /* y[i] = result */

    lea     rax, [rax + rdi*8]    /* advance row pointer by n doubles */
    inc     r8
    cmp     r8, rdi
    jb      .Lrow_loop
    ret

    .section .note.GNU-stack,"",@progbits
