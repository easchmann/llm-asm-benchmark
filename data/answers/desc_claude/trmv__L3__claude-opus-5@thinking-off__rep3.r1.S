    .text
    .globl trmv
    .type trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 *
 * Registers:
 *   rdi = n
 *   r8  = &L[i*n]   (current row base)
 *   r9  = i
 *   r10 = n*8       (row stride in bytes)
 *   r11 = i+1       (row length)
 *   rax = j
 *   rsi = scratch
 *   rdx = x, rcx = y
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8               /* row base = L */
    xorl    %r9d, %r9d              /* i = 0 */
    movq    %rdi, %r10
    shlq    $3, %r10                /* stride = n*8 bytes */

.Lrow_loop:
    leaq    1(%r9), %r11            /* len = i+1 */

    vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 (ymm) */
    vxorpd  %xmm1, %xmm1, %xmm1     /* acc1 (ymm) */
    vxorpd  %xmm6, %xmm6, %xmm6     /* acc2 (ymm) */
    vxorpd  %xmm7, %xmm7, %xmm7     /* acc3 (ymm) */
    vxorpd  %xmm8, %xmm8, %xmm8     /* scalar/128-bit tail acc */

    xorl    %eax, %eax              /* j = 0 */

    /* ---- 16 doubles per iteration ---- */
    movq    %r11, %rsi
    andq    $-16, %rsi              /* len rounded down to multiple of 16 */
    jz      .Lchk8
.Lloop16:
    vmovupd   (%r8,%rax,8), %ymm2
    vmovupd 32(%r8,%rax,8), %ymm3
    vmovupd 64(%r8,%rax,8), %ymm4
    vmovupd 96(%r8,%rax,8), %ymm5
    vmulpd    (%rdx,%rax,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmulpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vmulpd  96(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm7, %ymm7
    addq    $16, %rax
    cmpq    %rsi, %rax
    jb      .Lloop16

.Lchk8:
    leaq    8(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .Lchk4
    vmovupd   (%r8,%rax,8), %ymm2
    vmovupd 32(%r8,%rax,8), %ymm3
    vmulpd    (%rdx,%rax,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    movq    %rsi, %rax

.Lchk4:
    leaq    4(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .Lchk2
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    movq    %rsi, %rax

.Lchk2:
    leaq    2(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .Lchk1
    vmovupd (%r8,%rax,8), %xmm2
    vmulpd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddpd  %xmm2, %xmm8, %xmm8     /* 128-bit add: upper lanes of ymm8 are zero */
    movq    %rsi, %rax

.Lchk1:
    cmpq    %r11, %rax
    jae     .Lreduce
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm8, %xmm8     /* only touches the tail accumulator */

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm8, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9,8)

    addq    %r10, %r8               /* next row */
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
