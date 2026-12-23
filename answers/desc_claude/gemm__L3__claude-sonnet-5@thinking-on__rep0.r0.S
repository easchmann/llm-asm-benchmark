/* gemm: C = beta*C + alpha*A*B
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * SysV AMD64 arguments:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rcx = C
 *   r8  = A
 *   r9  = B
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vbroadcastsd %xmm0, %ymm8      /* ymm8 = alpha in all lanes, xmm8 low = alpha */
    vbroadcastsd %xmm1, %ymm9      /* ymm9 = beta  in all lanes, xmm9 low = beta  */

    xorq    %r10, %r10             /* i = 0 */
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    movq    %r10, %rax
    imulq   %rsi, %rax             /* rax = i*nj */
    leaq    (%rcx, %rax, 8), %r11  /* r11 = Cp = C + i*nj */

    /* scale row Cp[0..nj-1] by beta */
    xorq    %r12, %r12             /* j = 0 */
.Lscale_vec:
    leaq    4(%r12), %rax
    cmpq    %rsi, %rax
    jg      .Lscale_tail
    vmovupd (%r11, %r12, 8), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %r12, 8)
    movq    %rax, %r12
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    %rsi, %r12
    jge     .Lscale_done
    vmovsd  (%r11, %r12, 8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %r12, 8)
    incq    %r12
    jmp     .Lscale_tail
.Lscale_done:

    xorq    %r13, %r13             /* k = 0 */
.Lk_loop:
    cmpq    %rdx, %r13
    jge     .Lk_done

    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %r13, %rax             /* rax = i*nk + k */
    vmovsd  (%r8, %rax, 8), %xmm1  /* a = A[i,k] */
    vmulsd  %xmm8, %xmm1, %xmm1    /* t = alpha*a */
    vbroadcastsd %xmm1, %ymm10     /* ymm10 = t in all lanes, xmm10 low = t */

    movq    %r13, %rax
    imulq   %rsi, %rax             /* rax = k*nj */
    leaq    (%r9, %rax, 8), %r14   /* r14 = Bp = B + k*nj */

    xorq    %r12, %r12             /* j = 0 */
.Lj_vec:
    leaq    4(%r12), %rax
    cmpq    %rsi, %rax
    jg      .Lj_tail
    vmovupd (%r11, %r12, 8), %ymm0
    vmovupd (%r14, %r12, 8), %ymm1
    vmulpd  %ymm10, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %r12, 8)
    movq    %rax, %r12
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %rsi, %r12
    jge     .Lj_done
    vmovsd  (%r11, %r12, 8), %xmm0
    vmovsd  (%r14, %r12, 8), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %r12, 8)
    incq    %r12
    jmp     .Lj_tail
.Lj_done:

    incq    %r13
    jmp     .Lk_loop
.Lk_done:

    incq    %r10
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size gemm, .-gemm
