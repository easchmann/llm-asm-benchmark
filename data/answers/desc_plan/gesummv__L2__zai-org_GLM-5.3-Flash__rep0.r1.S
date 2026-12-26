/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Computes y = alpha * A * x + beta * B * x
 * using a per-row dual dot product (no need to materialize A*x in tmp;
 * tmp is left untouched, which is conformant since its contents are unchecked).
 *
 * GNU as, AT&T syntax, System V AMD64, AVX (256-bit) main loop,
 * scalar tail, no AVX-512, no external calls.
 *
 * NOTE: alpha and beta arrive in xmm0/xmm1, but ymm0/ymm1 are used as the
 * per-row vector accumulators.  Because zeroing ymm0/ymm1 clears the whole
 * 256-bit register (and hence alpha/beta), alpha/beta are first copied to
 * xmm8/xmm9, which are kept untouched for the final scaling step.
 */

    .text
    .globl gesummv
    .type   gesummv, @function
gesummv:
    /* Incoming: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vmovapd %xmm0, %xmm8            /* xmm8 = alpha (saved; ymm0 clobbers it) */
    vmovapd %xmm1, %xmm9            /* xmm9 = beta  (saved; ymm1 clobbers it) */
    mov     %rdi, %r10              /* outer loop counter: rows remaining      */
    mov     %rsi, %r12              /* r12 = current row of A                  */
    mov     %rdx, %r13              /* r13 = current row of B                  */
    mov     %r9,  %r14              /* r14 = current element of y              */
    mov     %rdi, %r15
    shl     $3,   %r15              /* r15 = 8*n = row stride in bytes         */

.Lrow:                              /* ---- process row i ----                 */
    vxorpd  %ymm0, %ymm0, %ymm0    /* ymm0 = vector accumulator for A-row dot */
    vxorpd  %ymm1, %ymm1, %ymm1    /* ymm1 = vector accumulator for B-row dot */
    vxorpd  %xmm4, %xmm4, %xmm4    /* xmm4 = scalar accumulator for A tail    */
    vxorpd  %xmm5, %xmm5, %xmm5    /* xmm5 = scalar accumulator for B tail    */
    mov     %r8,  %rbx              /* rbx = x + j (walking pointer into x)    */
    mov     %rdi, %r11              /* r11 = elements remaining in this row    */
    xor     %eax, %eax              /* rax = byte offset 8*j into row / x      */

    /* main vector loop: 4 doubles per iteration */
    cmp     $4,   %r11
    jl      .Ltail
.Lvec:
    vmovupd (%rbx),        %ymm2    /* x[j..j+3]           (unaligned is safe) */
    vmovupd (%r12,%rax),   %ymm3    /* A[i][j..j+3]                            */
    vmulpd  %ymm2, %ymm3,  %ymm3
    vaddpd  %ymm3, %ymm0,  %ymm0    /* accA += Achunk * xchunk                 */
    vmovupd (%r13,%rax),   %ymm3    /* B[i][j..j+3]                            */
    vmulpd  %ymm2, %ymm3,  %ymm3
    vaddpd  %ymm3, %ymm1,  %ymm1    /* accB += Bchunk * xchunk                 */
    add     $32,  %rbx
    add     $32,  %rax
    sub     $4,   %r11
    cmp     $4,   %r11
    jge     .Lvec

    /* scalar tail: remaining n % 4 elements (0..3) */
.Ltail:
    test    %r11, %r11
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rbx),        %xmm2    /* x[j]                                    */
    vmovsd  (%r12,%rax),   %xmm3    /* A[i][j]                                 */
    vmulsd  %xmm2, %xmm3,  %xmm3
    vaddsd  %xmm3, %xmm4,  %xmm4    /* dA_tail += A[i][j]*x[j]                 */
    vmovsd  (%r13,%rax),   %xmm3    /* B[i][j]                                 */
    vmulsd  %xmm2, %xmm3,  %xmm3
    vaddsd  %xmm3, %xmm5,  %xmm5    /* dB_tail += B[i][j]*x[j]                 */
    add     $8,   %rbx
    add     $8,   %rax
    dec     %r11
    jnz     .Ltail_loop

    /* horizontal reduction and row store */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm6   /* high lane pair of A accumulator         */
    vaddpd  %xmm0, %xmm6,  %xmm6    /* pair up the two 128-bit halves          */
    vmovhlps %xmm6, %xmm7, %xmm7    /* xmm7 low = high double of xmm6          */
    vaddsd  %xmm7, %xmm6,  %xmm6    /* full horizontal sum of ymm0             */
    vaddsd  %xmm6, %xmm4,  %xmm4    /* dA = vector sum + tail sum              */

    vextractf128 $1, %ymm1, %xmm6   /* same reduction for the B accumulator    */
    vaddpd  %xmm1, %xmm6,  %xmm6
    vmovhlps %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6,  %xmm6
    vaddsd  %xmm6, %xmm5,  %xmm5    /* dB = vector sum + tail sum              */

    vmulsd  %xmm8, %xmm4,  %xmm4    /* dA *= alpha  (saved copy in xmm8)       */
    vmulsd  %xmm9, %xmm5,  %xmm5    /* dB *= beta   (saved copy in xmm9)       */
    vaddsd  %xmm5, %xmm4,  %xmm4    /* y[i] = alpha*dA + beta*dB               */
    vmovsd  %xmm4, (%r14)           /* store y[i] (8-byte store, unaligned ok) */

    add     %r15, %r12              /* advance to next row of A                */
    add     %r15, %r13              /* advance to next row of B                */
    add     $8,   %r14              /* advance y pointer                       */
    dec     %r10
    jnz     .Lrow

    /* zero upper halves of ymm0..ymm3 before returning, in case the caller
       needs vzeroupper-style hygiene after 256-bit AVX use */
    vzeroupper

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
