/* trmv.S
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes: y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (lower-triangular row-major)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Uses only SSE2/AVX/AVX2 (no AVX-512), no calls.
 */

    .section .text
    .globl  trmv
    .type   trmv, @function

trmv:
    /* Register usage:
     *   rdi = n            (preserved)
     *   rsi = L base       (preserved)
     *   rdx = x base       (preserved)
     *   rcx = y base       (preserved)
     *   r8  = i (row index)
     *   r9  = j (element index within row / x)
     *   r10 = row base pointer = L + i*n
     *   r11 = remaining element count for current row
     *   rax = scratch (i*n)
     *   ymm0, ymm2 = load temps; ymm1 = product temp
     *   ymm3, ymm4 = accumulators
     */
    xor     %r8d, %r8d                  /* i = 0 */

.Lrow:
    /* r10 = L + i*n (byte address): i*n doubles * 8 bytes */
    mov     %r8, %rax
    imul    %rdi, %rax                  /* rax = i*n */
    lea     (%rsi,%rax,8), %r10         /* r10 = &L[i*n] */
    lea     1(%r8), %r11                /* count = i + 1 elements */
    xor     %r9d, %r9d                  /* j = 0 */

    vxorpd  %ymm3, %ymm3, %ymm3         /* acc0 = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4         /* acc1 = 0 */

.Lvec8:
    /* process 8 doubles per iteration with two accumulators */
    cmp     $8, %r11
    jb      .Lvec4
    vmovupd (%rdx,%r9,8), %ymm0         /* x[j..j+3] */
    vmovupd (%r10,%r9,8), %ymm2         /* L[i][j..j+3] */
    vmulpd  %ymm2, %ymm0, %ymm1         /* product */
    vaddpd  %ymm1, %ymm3, %ymm3         /* acc0 += product */
    vmovupd 32(%rdx,%r9,8), %ymm0       /* x[j+4..j+7] */
    vmovupd 32(%r10,%r9,8), %ymm2       /* L[i][j+4..j+7] */
    vmulpd  %ymm2, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4         /* acc1 += product */
    sub     $8, %r11
    add     $8, %r9
    jmp     .Lvec8

.Lvec4:
    /* process 4 doubles per iteration */
    cmp     $4, %r11
    jb      .Ltail
    vmovupd (%rdx,%r9,8), %ymm0
    vmovupd (%r10,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    add     $4, %r9
    sub     $4, %r11
    /* fall through to scalar tail for remaining 0..3 elements */

.Ltail:
    test    %r11, %r11
    jz      .Lcombine
.Ltail_loop:
    vmovsd  (%rdx,%r9,8), %xmm0         /* x[j] */
    vmovsd  (%r10,%r9,8), %xmm1         /* L[i][j] */
    vmulsd  %xmm1, %xmm0, %xmm2         /* product */
    vaddsd  %xmm2, %xmm3, %xmm3         /* acc += product */
    inc     %r9
    dec     %r11
    jnz     .Ltail_loop

.Lcombine:
    /* total = (horizontal sum of ymm3) + (horizontal sum of ymm4) */
    vaddpd  %ymm4, %ymm3, %ymm3         /* combine accumulators */
    vextractf128 $1, %ymm3, %xmm2       /* xmm2 = high 128 bits */
    vaddpd  %xmm2, %xmm3, %xmm3         /* lane0 = a0+a2, lane1 = a1+a3 */
    vhaddpd %xmm3, %xmm3, %xmm2         /* xmm2 low lane = grand total */
    vmovsd  %xmm2, (%rcx,%r8,8)         /* y[i] = total */

    inc     %r8
    cmp     %r8, %rdi
    ja      .Lrow                       /* while (i < n) */

    ret

    .size trmv, .-trmv

    /* Section type note: no writable data, no stack usage, no calls. */
