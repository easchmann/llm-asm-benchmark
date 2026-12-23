/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C = alpha*A*A^T + beta*C on the lower triangle (j <= i) of C, row-major.
 * Entries above the diagonal of C are left untouched.
 *
 * GNU assembler, AT&T syntax, x86-64 SysV. Uses AVX (256-bit) plus
 * VEX-encoded SSE2 scalar ops for remainders. No AVX-512, no library calls.
 *
 * Args at entry: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *                rdx = C, rcx = A
 */

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* copy pointer arguments out of volatile registers */
    movq   %rcx, %rbp             /* rbp = pristine A base */
    movq   %rdx, %r15             /* r15 = C base (row-i base, advanced per row) */

    /* keep alpha / beta */
    vmovapd %xmm0, %xmm14         /* xmm14 = alpha */
    vmovapd %xmm1, %xmm15         /* xmm15 = beta */
    vbroadcastsd %xmm15, %ymm6    /* ymm6 = beta broadcast (4 doubles) */

    /* strides in bytes */
    movq   %rsi, %r8
    shlq   $3, %r8                /* r8 = 8*m  (A row stride, also k-loop limit) */
    movq   %rdi, %r9
    shlq   $3, %r9                /* r9 = 8*n  (C row stride) */

    movq   %rbp, %r14             /* r14 = A base (row-i base) */
    xorl   %r12d, %r12d           /* i = 0 */

.Lrow_loop:
    /* ---- beta pre-scale of C row i, elements 0..i inclusive ---- */
    leaq   1(%r12), %rcx
    shlq   $3, %rcx               /* limit = 8*(i+1) bytes */
    xorl   %eax, %eax             /* q = 0 byte offset */
.Lbeta_vec:
    leaq   32(%rax), %r11
    cmpq   %rcx, %r11
    ja     .Lbeta_tail
    vmulpd (%r15,%rax), %ymm6, %ymm2
    vmovupd %ymm2, (%r15,%rax)
    addq   $32, %rax
    jmp    .Lbeta_vec
.Lbeta_tail:
    cmpq   %rcx, %rax
    jae    .Lbeta_done
    vmovsd (%r15,%rax), %xmm10
    vmulsd %xmm15, %xmm10, %xmm10
    vmovsd %xmm10, (%r15,%rax)
    addq   $8, %rax
    jmp    .Lbeta_tail
.Lbeta_done:

    /* ---- columns: j = 0 .. i inclusive, rbx = A row j base ---- */
    movq   %rbp, %rbx
    xorl   %r13d, %r13d
.Lj_loop:
    /* dot(row_i(A), row_j(A)): ymm0, ymm1 vector accumulators, xmm11 tail */
    vxorpd %xmm0, %xmm0, %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vxorpd %xmm11, %xmm11, %xmm11
    xorl   %r10d, %r10d           /* k byte offset */

.Lk_vec64:
    leaq   64(%r10), %r11
    cmpq   %r8, %r11
    ja     .Lk_vec32
    vmovupd (%r14,%r10), %ymm2
    vmovupd (%rbx,%r10), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd 32(%r14,%r10), %ymm2
    vmovupd 32(%rbx,%r10), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq   $64, %r10
    jmp    .Lk_vec64

.Lk_vec32:
    leaq   32(%r10), %r11
    cmpq   %r8, %r11
    ja     .Lk_tail
    vmovupd (%r14,%r10), %ymm2
    vmovupd (%rbx,%r10), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq   $32, %r10
    jmp    .Lk_vec32

.Lk_tail:
    cmpq   %r8, %r10
    jae    .Lk_reduce
    vmovsd (%r14,%r10), %xmm10
    vmulsd (%rbx,%r10), %xmm10, %xmm10
    vaddsd %xmm10, %xmm11, %xmm11
    addq   $8, %r10
    jmp    .Lk_tail

.Lk_reduce:
    /* horizontal sum of ymm0 and ymm1 into xmm0 lane 0 */
    vextractf128 $1, %ymm0, %xmm10
    vaddpd %xmm10, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm10
    vaddpd %xmm10, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm10
    vaddsd %xmm10, %xmm0, %xmm0
    /* fold scalar tail (zero if tail never ran) */
    vaddsd %xmm11, %xmm0, %xmm0
    /* scale by alpha, add beta*C[i][j] (already pre-scaled), store */
    vmulsd %xmm14, %xmm0, %xmm0
    vaddsd (%r15,%r13,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r13,8)

    addq   %r8, %rbx              /* next row j of A */
    incq   %r13
    cmpq   %r12, %r13
    jle    .Lj_loop

    /* ---- next row ---- */
    addq   %r8, %r14              /* A row i+1 */
    addq   %r9, %r15              /* C row i+1 */
    incq   %r12
    cmpq   %rdi, %r12
    jl     .Lrow_loop

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size syrk, . - syrk
