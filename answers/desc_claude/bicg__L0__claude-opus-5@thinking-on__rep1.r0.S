    .text
    .globl  bicg
    .type   bicg, @function

/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   rdi = m
 *   rsi = n
 *   rdx = A        (n x m, row-major)
 *   rcx = s        (m elements, output)
 *   r8  = q        (n elements, output)
 *   r9  = p        (m elements)
 *   16(%rbp) = r   (n elements)
 */

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13

    movq    16(%rbp), %r10          /* r pointer */

    /* vector trip counts */
    movq    %rdi, %r11
    andq    $-8, %r11               /* m rounded down to multiple of 8 */
    movq    %rdi, %r13
    andq    $-4, %r13               /* m rounded down to multiple of 4 */

/* ---------------- s[0..m-1] = 0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    cmpq    %r13, %rax
    jge     .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jge     .Lzero_done
.Lzero_s:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lzero_s
.Lzero_done:

/* ---------------- outer loop over i ---------------- */
    xorq    %r12, %r12                      /* i = 0 */

.Li_loop:
    vbroadcastsd (%r10,%r12,8), %ymm1       /* ymm1 = r[i] (all lanes) */
    vxorpd  %xmm2, %xmm2, %xmm2             /* q accumulator 0 */
    vxorpd  %xmm3, %xmm3, %xmm3             /* q accumulator 1 */
    xorq    %rax, %rax                      /* j = 0 */

    cmpq    %r11, %rax
    jge     .Lj4_check

/* ---- 8 doubles per iteration ---- */
.Lj8_loop:
    vmovupd (%rdx,%rax,8), %ymm4            /* A[i][j..j+3]   */
    vmovupd 32(%rdx,%rax,8), %ymm5          /* A[i][j+4..j+7] */

    vmulpd  %ymm1, %ymm4, %ymm6             /* r[i]*A */
    vmulpd  %ymm1, %ymm5, %ymm7
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6     /* + s[j..]    */
    vaddpd  32(%rcx,%rax,8), %ymm7, %ymm7
    vmovupd %ymm6, (%rcx,%rax,8)            /* store s     */
    vmovupd %ymm7, 32(%rcx,%rax,8)

    vmulpd  (%r9,%rax,8), %ymm4, %ymm4      /* A*p[j..]    */
    vmulpd  32(%r9,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $8, %rax
    cmpq    %r11, %rax
    jl      .Lj8_loop

.Lj4_check:
    vaddpd  %ymm3, %ymm2, %ymm2
    cmpq    %r13, %rax
    jge     .Lhsum

/* ---- one block of 4 doubles (at most one) ---- */
    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm6
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rax

/* ---- reduce q accumulator to a scalar ---- */
.Lhsum:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2             /* low lane = total */

/* ---- scalar remainder ---- */
    cmpq    %rdi, %rax
    jge     .Lj_done
.Lj_tail:
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm6
    vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm4, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lj_tail

.Lj_done:
    vmovsd  %xmm2, (%r8,%r12,8)             /* q[i] */

    leaq    (%rdx,%rdi,8), %rdx             /* A += m */
    incq    %r12
    cmpq    %rsi, %r12
    jl      .Li_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
