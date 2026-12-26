    .text
    .globl  syrk
    .type   syrk, @function

/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 * Row-major, C is n x n, A is n x m. Updates only j <= i of C.
 */
syrk:
    pushq   %rbx
    vmovapd %xmm0, %xmm6            /* alpha */
    vmovapd %xmm1, %xmm7            /* beta  */

    xorl    %r8d, %r8d              /* i = 0 */
.L_i_loop:
    cmpq    %rdi, %r8
    jge     .L_done

    movq    %r8, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r10     /* r10 = &A[i][0] */

    xorl    %r9d, %r9d              /* j = 0 */
.L_j_loop:
    cmpq    %r8, %r9                /* j > i -> done with row */
    jg      .L_next_i

    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r11     /* r11 = &A[j][0] */

    /* dot = sum_k A[i][k] * A[j][k] */
    vxorpd  %ymm2, %ymm2, %ymm2     /* accumulators */
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rsi, %rbx
    andq    $-8, %rbx               /* bound for 8-wide loop */
    xorl    %eax, %eax              /* k = 0 */

.L_k_vec8:
    cmpq    %rbx, %rax
    jge     .L_k_vec4_setup
    vmovupd (%r10,%rax,8),  %ymm0
    vmovupd (%r11,%rax,8),  %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 32(%r10,%rax,8), %ymm0
    vmovupd 32(%r11,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $8, %rax
    jmp     .L_k_vec8

.L_k_vec4_setup:
    movq    %rsi, %rbx
    andq    $-4, %rbx               /* bound for 4-wide loop */
.L_k_vec4:
    cmpq    %rbx, %rax
    jge     .L_k_scalar
    vmovupd (%r10,%rax,8),  %ymm0
    vmovupd (%r11,%rax,8),  %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .L_k_vec4

.L_k_scalar:                        /* remaining m & 3 elements */
    cmpq    %rsi, %rax
    jge     .L_k_reduce
    vmovsd  (%r10,%rax,8), %xmm0
    vmulsd  (%r11,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %rax
    jmp     .L_k_scalar

.L_k_reduce:                        /* horizontal sum -> xmm2 low */
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    /* C[i*n+j] = beta*C[i*n+j] + alpha*dot */
    movq    %r8, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3     /* beta * C  */
    vmulsd  %xmm6, %xmm2, %xmm2     /* alpha * dot */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

    incq    %r9
    jmp     .L_j_loop

.L_next_i:
    incq    %r8
    jmp     .L_i_loop

.L_done:
    vzeroupper
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
