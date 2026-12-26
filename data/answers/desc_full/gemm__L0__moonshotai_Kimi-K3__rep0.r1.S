    .text
    .globl gemm
    .type gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
             double *C, const double *A, const double *B)
   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
   rcx = C, r8 = A, r9 = B
   System V AMD64: no calls made; r12-r14 saved/restored. */
gemm:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* broadcast alpha into all 4 lanes of ymm2, beta into all 4 of ymm3
       (upper bits of incoming xmm0/xmm1 are unspecified, so copy lane 0
       explicitly instead of just inserting the whole xmm) */
    vunpcklpd %xmm0, %xmm0, %xmm2          /* xmm2 = [alpha, alpha] */
    vinsertf128 $1, %xmm2, %ymm2, %ymm2    /* ymm2 = [alpha]*4 */
    vunpcklpd %xmm1, %xmm1, %xmm3          /* xmm3 = [beta, beta] */
    vinsertf128 $1, %xmm3, %ymm3, %ymm3    /* ymm3 = [beta]*4 */

    xorq    %r10, %r10                     /* i = 0 */
.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone

    /* r11 = &C[i*nj] */
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r11

    /* ---- C[i*nj + j] *= beta for all j ---- */
    xorq    %r14, %r14                     /* j = 0 */
.Lbeta_vec:
    movq    %rsi, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .Lbeta_rem
    vmovupd (%r11,%r14,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .Lbeta_vec
.Lbeta_rem:
    cmpq    %rsi, %r14
    jge     .Lk_init
    vmovsd  (%r11,%r14,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r14,8)
    incq    %r14
    jmp     .Lbeta_rem

    /* ---- for k: C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j] ---- */
.Lk_init:
    xorq    %r12, %r12                     /* k = 0 */
.Lk_loop:
    cmpq    %rdx, %r12
    jge     .Lnext_i

    /* t = alpha * A[i*nk + k], broadcast to all 4 lanes of ymm4 */
    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %r12, %rax
    vmovsd  (%r8,%rax,8), %xmm4            /* xmm4 = [A, 0] */
    vmulsd  %xmm2, %xmm4, %xmm4            /* xmm4 = [t, 0] */
    vunpcklpd %xmm4, %xmm4, %xmm4          /* xmm4 = [t, t] */
    vinsertf128 $1, %xmm4, %ymm4, %ymm4    /* ymm4 = [t]*4 */

    /* r13 = &B[k*nj] */
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r9,%rax,8), %r13

    xorq    %r14, %r14                     /* j = 0 */
.Lj_vec:
    movq    %rsi, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .Lj_rem
    vmovupd (%r11,%r14,8), %ymm5
    vmovupd (%r13,%r14,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .Lj_vec
.Lj_rem:
    cmpq    %rsi, %r14
    jge     .Lk_next
    vmovsd  (%r11,%r14,8), %xmm5
    vmovsd  (%r13,%r14,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%r14,8)
    incq    %r14
    jmp     .Lj_rem

.Lk_next:
    incq    %r12
    jmp     .Lk_loop

.Lnext_i:
    incq    %r10
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
