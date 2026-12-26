/* fwd_bwd_apply: g = M*w , h = M^T*z
 *
 * void fwd_bwd_apply(const double *w,   // rdi, cols elements
 *                    double *g,         // rsi, rows elements (out)
 *                    const double *M,   // rdx, rows x cols, column-major
 *                    long cols,         // rcx
 *                    double *h,         // r8,  cols elements (out)
 *                    const double *z,   // r9,  rows elements
 *                    long rows)         // 8(%rsp) on entry
 *
 * Single streaming pass over M: for each column j we simultaneously
 * accumulate g += M[:,j]*w[j] and h[j] = dot(M[:,j], z).
 * Columns are processed two at a time so that g is loaded/stored
 * only once per pair of columns.
 */

    .text
    .globl  fwd_bwd_apply
    .type   fwd_bwd_apply, @function
fwd_bwd_apply:
    push    %rbp
    push    %r12
    push    %r13

    mov     32(%rsp), %r13          /* r13 = rows */
    mov     %r13, %r11
    shl     $3, %r11                /* r11 = rows*8 = column stride in bytes */

    /* ---- g[0..rows-1] = 0 ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rbp, %rbp
    mov     %r13, %rax
.Lzero:
    vmovsd  %xmm0, (%rsi,%rbp)
    add     $8, %rbp
    dec     %rax
    jnz     .Lzero

/* ================= two columns at a time ================= */
.Lcol2_check:
    cmp     $2, %rcx
    jl      .Lcol1_check

    vbroadcastsd (%rdi), %ymm0              /* w[j]   */
    vbroadcastsd 8(%rdi), %ymm1             /* w[j+1] */
    vxorpd  %ymm2, %ymm2, %ymm2             /* acc for h[j]   */
    vxorpd  %ymm3, %ymm3, %ymm3             /* acc for h[j+1] */

    lea     (%rdx,%r11), %r12               /* pointer to column j+1 */
    xor     %rbp, %rbp
    mov     %r13, %rax
    cmp     $4, %rax
    jl      .L2tailprep

.L2vec:
    vmovupd (%rdx,%rbp), %ymm4              /* m0 */
    vmovupd (%r12,%rbp), %ymm5              /* m1 */
    vmovupd (%rsi,%rbp), %ymm6              /* g  */
    vmovupd (%r9,%rbp), %ymm7               /* z  */

    vmulpd  %ymm0, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rbp)

    vmulpd  %ymm7, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm7, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3

    add     $32, %rbp
    sub     $4, %rax
    cmp     $4, %rax
    jge     .L2vec

.L2tailprep:
    /* horizontal reduce the two accumulators to scalars */
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm8
    vaddpd  %xmm8, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3

    test    %rax, %rax
    jz      .L2done
.L2tail:
    vmovsd  (%rdx,%rbp), %xmm4
    vmovsd  (%r12,%rbp), %xmm5
    vmovsd  (%rsi,%rbp), %xmm6
    vmovsd  (%r9,%rbp), %xmm7

    vmulsd  %xmm0, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm1, %xmm5, %xmm8
    vaddsd  %xmm8, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rbp)

    vmulsd  %xmm7, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm5, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3

    add     $8, %rbp
    dec     %rax
    jnz     .L2tail

.L2done:
    vmovsd  %xmm2, (%r8)
    vmovsd  %xmm3, 8(%r8)

    add     $16, %rdi
    add     $16, %r8
    lea     (%r12,%r11), %rdx               /* advance two columns */
    sub     $2, %rcx
    jmp     .Lcol2_check

/* ================= possible last single column ================= */
.Lcol1_check:
    test    %rcx, %rcx
    jz      .Ldone

    vbroadcastsd (%rdi), %ymm0
    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %rbp, %rbp
    mov     %r13, %rax
    cmp     $4, %rax
    jl      .L1tailprep

.L1vec:
    vmovupd (%rdx,%rbp), %ymm4
    vmovupd (%rsi,%rbp), %ymm6
    vmovupd (%r9,%rbp), %ymm7

    vmulpd  %ymm0, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rbp)

    vmulpd  %ymm7, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2

    add     $32, %rbp
    sub     $4, %rax
    cmp     $4, %rax
    jge     .L1vec

.L1tailprep:
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2

    test    %rax, %rax
    jz      .L1done
.L1tail:
    vmovsd  (%rdx,%rbp), %xmm4
    vmovsd  (%rsi,%rbp), %xmm6
    vmovsd  (%r9,%rbp), %xmm7

    vmulsd  %xmm0, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rbp)

    vmulsd  %xmm7, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2

    add     $8, %rbp
    dec     %rax
    jnz     .L1tail

.L1done:
    vmovsd  %xmm2, (%r8)

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size   fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
