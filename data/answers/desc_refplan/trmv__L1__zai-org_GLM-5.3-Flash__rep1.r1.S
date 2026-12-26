/* void trmv(long n, const double *L, const double *x, double *y)
 * For each row i: y[i] = sum_{j=0..i} L[i][j] * x[j]
 * L is row-major; only entries with j <= i are read.
 * GNU as, AT&T syntax, System V AMD64. Uses AVX (256-bit) + scalar tail.
 * No calls, no stack frame, no AVX-512.
 */

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    /* args: %rdi = n, %rsi = L, %rdx = x, %rcx = y */

    mov     %rdi, %rax
    shl     $3, %rax                /* %rax = 8*n: row stride of L in bytes */

    xor     %r8d, %r8d              /* %r8 = i = 0 */

.Lrow_loop:
    cmp     %rdi, %r8               /* while (i < n) */
    jae     .Ldone

    lea     1(%r8), %r10            /* %r10 = i + 1 (entry count for row i) */
    mov     %r10, %r11
    and     $-4, %r11               /* %r11 = (i+1) & ~3 (vector part bound) */

    xor     %r9d, %r9d              /* %r9 = j = 0 */
    vxorps  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator */

    /* ---- vector part: j in [0, r11), step 4 ---- */
.Lvec_loop:
    cmp     %r11, %r9
    jae     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1     /* L[i][j..j+3] */
    vmovupd (%rdx,%r9,8), %ymm2     /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    jmp     .Lvec_loop

    /* ---- reduce the 4 lanes: xmm0 = (a0+a2, a1+a3) ---- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    /* ---- scalar tail: j in [r11, i] ---- */
.Lscal_loop:
    cmp     %r10, %r9               /* j < i+1  <=>  j <= i */
    jae     .Lstore
    movsd   (%rsi,%r9,8), %xmm1     /* L[i][j] */
    movsd   (%rdx,%r9,8), %xmm2     /* x[j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0            /* accumulate into lane 0 */
    inc     %r9
    jmp     .Lscal_loop

    /* ---- store y[i] ---- */
.Lstore:
    vhaddpd %xmm0, %xmm0, %xmm0     /* lane0 = low + high = total sum */
    movsd   %xmm0, (%rcx,%r8,8)     /* y[i] = sum */

    add     %rax, %rsi              /* advance L to next row (8*n bytes) */
    inc     %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
