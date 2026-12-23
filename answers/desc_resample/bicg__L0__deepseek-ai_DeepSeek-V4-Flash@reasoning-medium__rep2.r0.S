/* bicg: 
   void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
*/
    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* s */
    movq    %r8,  %rbx          /* q */
    movq    %r9,  %rcx          /* p */
    movq    16(%rbp), %rdi      /* r */

    /* Compute m-4 for vector-loop limit, store in %r10 */
    movq    %r12, %r10
    subq    $4, %r10

    /* ------------- Zero the s array ------------- */
    movq    %r12, %rax
    shrq    $2, %rax            /* number of 4-element chunks */
    xorl    %r8d, %r8d          /* i = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0 /* zero vector */

.Lzero_vec:
    testq   %rax, %rax
    jz      .Lzero_scalar_begin
    vmovupd %ymm0, (%r15,%r8,8)
    addq    $4, %r8
    decq    %rax
    jmp     .Lzero_vec

.Lzero_scalar_begin:
    cmpq    %r12, %r8
    jge     .Lzero_done
.Lzero_scalar:
    movsd   %xmm0, (%r15,%r8,8)
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lzero_scalar
.Lzero_done:

    /* A pointer for current row; start at A */
    movq    %r14, %r9

    /* i = 0 */
    xorl    %esi, %esi          /* i used as outer loop counter */

.Louter:
    cmpq    %r13, %rsi          /* i < n ? */
    jge     .Ldone

    /* r_i = r[i] */
    movsd   (%rdi,%rsi,8), %xmm5
    vbroadcastsd %xmm5, %ymm5   /* ymm5 = r_i replicated 4 times */

    /* q_i scalar accumulators */
    vxorpd  %xmm6, %xmm6, %xmm6 /* scalar q_i accumulator */
    vxorpd  %ymm7, %ymm7, %ymm7 /* vector q_i accumulator (4 lanes) */

    /* j = 0 */
    xorl    %r8d, %r8d

    /* Vector loop: while (j <= m-4) */
    cmpq    %r10, %r8
    jg      .Lscalar_start

.Lvec_loop:
    /* A[j..j+3] */
    vmovupd (%r9,%r8,8), %ymm0
    /* p[j..j+3] */
    vmovupd (%rcx,%r8,8), %ymm1
    /* prod = A*p */
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7      /* accumulate q_i vector */

    /* s[j..j+3] += r_i * A[j..j+3] */
    vmulpd  %ymm5, %ymm0, %ymm3
    vmovupd (%r15,%r8,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%r8,8)

    addq    $4, %r8
    cmpq    %r10, %r8
    jle     .Lvec_loop

.Lscalar_start:
    /* Scalar remainder: while (j < m) */
    cmpq    %r12, %r8
    jge     .Lend_inner

.Lscalar_loop:
    /* A_val = A[j] */
    movsd   (%r9,%r8,8), %xmm0
    /* p_val = p[j] */
    movsd   (%rcx,%r8,8), %xmm1
    /* q_i += A_val * p_val */
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6

    /* s[j] += r_i * A_val */
    vmulsd  %xmm5, %xmm0, %xmm3
    movsd   (%r15,%r8,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, (%r15,%r8,8)

    incq    %r8
    cmpq    %r12, %r8
    jl      .Lscalar_loop

.Lend_inner:
    /* Horizontal sum of ymm7 and add to xmm6 */
    vmovapd %ymm7, %ymm8
    vperm2f128 $1, %ymm7, %ymm7, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vextractf128 $0, %ymm7, %xmm8
    vhaddpd %xmm8, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm6, %xmm6

    /* q[i] = q_i */
    movsd   %xmm6, (%rbx,%rsi,8)

    /* Advance A row pointer by m*8 bytes */
    leaq    (%r9,%r12,8), %r9

    /* i++ */
    incq    %rsi
    jmp     .Louter

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
