/*
 * bicg: s = A^T r ; q = A p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   rdi = m
 *   rsi = n
 *   rdx = A   (row-major n x m, A[i*m + j])
 *   rcx = s   (m elements, output)
 *   r8  = q   (n elements, output)
 *   r9  = p   (m elements)
 *   8(%rsp) = r (n elements)  -- 7th argument on the stack
 *
 * Uses AVX (4 doubles per vector op). No calls are made.
 */

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10           /* r (stack argument) */
    pushq   %rbx
    pushq   %r12

    /* r12 = m rounded down to a multiple of 4 */
    movq    %rdi, %r12
    andq    $-4, %r12

    /* -------- s[0..m) = 0 -------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ebx, %ebx              /* j = 0 */
.Lzero_vec:
    cmpq    %r12, %rbx
    jae     .Lzero_scalar
    vmovupd %ymm0, (%rcx,%rbx,8)
    addq    $4, %rbx
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %rdi, %rbx
    jae     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rbx,8)
    incq    %rbx
    jmp     .Lzero_scalar
.Lzero_done:

    /* -------- main loop over rows -------- */
    xorl    %eax, %eax              /* i = 0 */
    movq    %rdx, %r11              /* r11 = &A[i*m] */
.Louter:
    cmpq    %rsi, %rax
    jae     .Ldone

    vbroadcastsd (%r10,%rax,8), %ymm2   /* ymm2 = r[i] in all lanes */
    vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator for q[i]   */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator for q[i]   */

    xorl    %ebx, %ebx              /* j = 0 */

    /* inner loop: 4 columns per iteration */
.Linner_vec:
    cmpq    %r12, %rbx
    jae     .Linner_scalar
    vmovupd (%r11,%rbx,8), %ymm0    /* A[i][j..j+3]          */
    vmovupd (%r9,%rbx,8), %ymm1     /* p[j..j+3]             */
    vmulpd  %ymm1, %ymm0, %ymm1     /* A*p                   */
    vaddpd  %ymm1, %ymm3, %ymm3     /* q-acc += A*p          */
    vmulpd  %ymm2, %ymm0, %ymm0     /* r[i]*A                */
    vmovupd (%rcx,%rbx,8), %ymm1    /* s[j..j+3]             */
    vaddpd  %ymm0, %ymm1, %ymm1     /* s += r[i]*A           */
    vmovupd %ymm1, (%rcx,%rbx,8)
    addq    $4, %rbx
    jmp     .Linner_vec

    /* inner loop: remaining m % 4 columns */
.Linner_scalar:
    cmpq    %rdi, %rbx
    jae     .Lhsum
    vmovsd  (%r11,%rbx,8), %xmm0    /* A[i][j]               */
    vmulsd  %xmm2, %xmm0, %xmm1     /* r[i]*A (low lane)     */
    vmovsd  (%rcx,%rbx,8), %xmm5
    vaddsd  %xmm1, %xmm5, %xmm5     /* s[j] += r[i]*A        */
    vmovsd  %xmm5, (%rcx,%rbx,8)
    vmulsd  (%r9,%rbx,8), %xmm0, %xmm0  /* A*p               */
    vaddsd  %xmm0, %xmm4, %xmm4     /* q-acc += A*p          */
    incq    %rbx
    jmp     .Linner_scalar

    /* horizontal sum of ymm3, plus scalar tail, store q[i] */
.Lhsum:
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm0, %xmm3, %xmm3     /* low128 += high128     */
    vunpckhpd %xmm3, %xmm3, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3     /* add scalar remainder  */
    vmovsd  %xmm3, (%r8,%rax,8)     /* q[i]                  */

    leaq    (%r11,%rdi,8), %r11     /* advance row by m doubles */
    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
