.text
.globl bicg
/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *          const double *p, const double *r)
 *
 * Computes:
 *   s = 0
 *   for i in 0..n-1:
 *       q[i] = sum_j A[i*m+j] * p[j]
 *       for j in 0..m-1:
 *           s[j] += r[i] * A[i*m+j]
 *
 * Uses AVX2/SSE2, unaligned accesses (vmovupd).
 */
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee‑saved registers */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* s */
    /* r8 = q, r9 = p, r on stack at 16(%rbp) after prologue */

    /* ---------- zero s[0..m-1] ---------- */
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r12, %rax
    shrq    $2, %rax            /* full 4-element chunks */
    xorq    %rdi, %rdi          /* index j */
    testq   %rax, %rax
    je      .Lzero_tail
.Lzero_loop:
    vmovupd %ymm0, (%r15,%rdi,8)
    addq    $4, %rdi
    decq    %rax
    jnz     .Lzero_loop
.Lzero_tail:
    movq    %r12, %rax
    andq    $3, %rax            /* remainder */
    testq   %rax, %rax
    je      .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%r15,%rdi,8)   /* zero double is all zero bits */
    incq    %rdi
    decq    %rax
    jnz     .Lzero_tail_loop
.Lzero_done:

    /* stride between consecutive rows = m * sizeof(double) = m*8 */
    movq    %r12, %rbx
    shlq    $3, %rbx

    /* row_ptr = A */
    movq    %r14, %r11

    /* load r pointer */
    movq    16(%rbp), %rcx

    /* outer loop: i = 0..n-1 */
    xorq    %r10, %r10          /* i = 0 */
    testq   %r13, %r13
    jz      .Ldone

.Lrow_loop:
    /* r_i = r[i] */
    movsd   (%rcx,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm5   /* ymm5 = r_i broadcast */

    /* q accumulator = 0 */
    vpxor   %ymm3, %ymm3, %ymm3

    /* inner loop: j in chunks of 4 */
    movq    %r12, %rax
    shrq    $2, %rax
    xorq    %rdi, %rdi          /* j index */
    testq   %rax, %rax
    je      .Lq_tail

.Lq_vector_loop:
    vmovupd (%r9,%rdi,8), %ymm0    /* p[j..j+3] */
    vmovupd (%r11,%rdi,8), %ymm1   /* A[i][j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3    /* accumulate q */

    vmulpd  %ymm1, %ymm5, %ymm6    /* r_i * A */
    vmovupd (%r15,%rdi,8), %ymm7   /* old s[j..j+3] */
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rdi,8)

    addq    $4, %rdi
    decq    %rax
    jnz     .Lq_vector_loop

.Lq_tail:
    /* tail elements (0..3) */
    movq    %r12, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lq_store

    vxorpd  %xmm0, %xmm0, %xmm0   /* scalar tail sum for q */

.Lq_tail_loop:
    /* p[j] */
    movsd   (%r9,%rdi,8), %xmm1
    /* A[i][j] */
    movsd   (%r11,%rdi,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0           /* acc += p*A */

    /* s[j] += r_i * A[i][j] */
    movsd   (%r11,%rdi,8), %xmm8   /* A again */
    mulsd   %xmm4, %xmm8
    movsd   (%r15,%rdi,8), %xmm9
    addsd   %xmm8, %xmm9
    movsd   %xmm9, (%r15,%rdi,8)

    incq    %rdi
    decq    %rax
    jnz     .Lq_tail_loop

.Lq_store:
    /* reduce ymm3 (4 sums) + add scalar tail sum */
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %ymm3, %xmm1, %xmm1   /* low + high */
    vhaddpd %xmm1, %xmm1, %xmm1   /* sum of two doubles */
    vaddsd  %xmm0, %xmm1, %xmm1   /* add tail scalar */

    /* store to q[i] */
    movsd   %xmm1, (%r8,%r10,8)

    /* advance row_ptr to next row */
    addq    %rbx, %r11
    incq    %r10
    cmpq    %r13, %r10
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
