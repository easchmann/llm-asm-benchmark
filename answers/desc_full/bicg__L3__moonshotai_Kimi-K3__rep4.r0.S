/* bicg: s = A^T * r ; q = A * p
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rbp+16] = r
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    16(%rbp), %r10          /* r10 = r */

    movq    %rdi, %r11
    andq    $-4, %r11               /* r11 = m rounded down to multiple of 4 */

    /* s[0..m) = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lzero_vec:
    cmpq    %r11, %rax
    jae     .Lzero_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %rdi, %rax
    jae     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar
.Lzero_done:

    xorq    %r12, %r12              /* i = 0 */
.Louter:
    cmpq    %rsi, %r12
    jae     .Ldone

    movq    %r12, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %r13     /* r13 = &A[i*m] */

    vbroadcastsd (%r10,%r12,8), %ymm1   /* ymm1 = r[i] in all lanes */
    vxorpd  %ymm2, %ymm2, %ymm2         /* vector accumulator for q[i] */
    vxorpd  %xmm6, %xmm6, %xmm6         /* scalar tail accumulator for q[i] */

    xorq    %r14, %r14              /* j = 0 */
.Linner_vec:
    cmpq    %r11, %r14
    jae     .Linner_scalar
    vmovupd (%r13,%r14,8), %ymm3        /* A[i][j..j+3] */
    vmulpd  %ymm1, %ymm3, %ymm4         /* r[i] * A[i][j..j+3] */
    vaddpd  (%rcx,%r14,8), %ymm4, %ymm4 /* s[j..j+3] += ... */
    vmovupd %ymm4, (%rcx,%r14,8)
    vmulpd  (%r9,%r14,8), %ymm3, %ymm5  /* A[i][j..j+3] * p[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %r14
    jmp     .Linner_vec
.Linner_scalar:
    cmpq    %rdi, %r14
    jae     .Lrow_end
    vmovsd  (%r13,%r14,8), %xmm3        /* A[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm4         /* r[i] * A[i][j] */
    vaddsd  (%rcx,%r14,8), %xmm4, %xmm4 /* s[j] += ... */
    vmovsd  %xmm4, (%rcx,%r14,8)
    vmulsd  (%r9,%r14,8), %xmm3, %xmm5  /* A[i][j] * p[j] */
    vaddsd  %xmm5, %xmm6, %xmm6
    incq    %r14
    jmp     .Linner_scalar
.Lrow_end:
    /* q[i] = horizontal_sum(ymm2) + xmm6 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r12,8)

    incq    %r12
    jmp     .Louter
.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
