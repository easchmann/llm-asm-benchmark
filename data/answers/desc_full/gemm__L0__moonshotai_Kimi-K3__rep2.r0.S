/* gemm: C = alpha*A*B + beta*C, row-major, AVX/AVX2, System V ABI
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 * rcx = C, r8 = A, r9 = B
 */
        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd    %xmm0, %ymm6    /* alpha in all 4 lanes */
        vbroadcastsd    %xmm1, %ymm7    /* beta  in all 4 lanes */

        movq    %rsi, %r15
        shlq    $3, %r15                /* r15 = nj * 8 (row stride) */

        xorq    %r10, %r10              /* i = 0 */
        movq    %rcx, %r11              /* r11 = &C[i*nj]  */
        movq    %r8,  %rbx              /* rbx = &A[i*nk]  */

.Li_loop:
        cmpq    %rdi, %r10
        jae     .Ldone

        /* ---------- C[i*nj + j] *= beta ---------- */
        xorq    %r14, %r14              /* j = 0 */
        movq    %rsi, %rax
        andq    $-16, %rax              /* nj rounded down to multiple of 16 */
.Lbeta16:
        cmpq    %rax, %r14
        jae     .Lbeta4setup
        vmovupd (%r11,%r14,8),   %ymm8
        vmovupd 32(%r11,%r14,8), %ymm9
        vmovupd 64(%r11,%r14,8), %ymm10
        vmovupd 96(%r11,%r14,8), %ymm11
        vmulpd  %ymm7, %ymm8,  %ymm8
        vmulpd  %ymm7, %ymm9,  %ymm9
        vmulpd  %ymm7, %ymm10, %ymm10
        vmulpd  %ymm7, %ymm11, %ymm11
        vmovupd %ymm8,  (%r11,%r14,8)
        vmovupd %ymm9,  32(%r11,%r14,8)
        vmovupd %ymm10, 64(%r11,%r14,8)
        vmovupd %ymm11, 96(%r11,%r14,8)
        addq    $16, %r14
        jmp     .Lbeta16
.Lbeta4setup:
        movq    %rsi, %rax
        andq    $-4, %rax               /* nj rounded down to multiple of 4 */
.Lbeta4:
        cmpq    %rax, %r14
        jae     .Lbeta1
        vmovupd (%r11,%r14,8), %ymm8
        vmulpd  %ymm7, %ymm8, %ymm8
        vmovupd %ymm8, (%r11,%r14,8)
        addq    $4, %r14
        jmp     .Lbeta4
.Lbeta1:
        cmpq    %rsi, %r14
        jae     .Lbeta_done
        vmovsd  (%r11,%r14,8), %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vmovsd  %xmm8, (%r11,%r14,8)
        incq    %r14
        jmp     .Lbeta1
.Lbeta_done:

        /* ---------- C[i,:] += alpha * A[i,k] * B[k,:] ---------- */
        xorq    %r12, %r12              /* k = 0 */
        movq    %r9, %r13               /* r13 = &B[k*nj] */
.Lk_loop:
        cmpq    %rdx, %r12
        jae     .Lk_done

        vmovsd  (%rbx,%r12,8), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5     /* alpha * A[i*nk + k] */
        vbroadcastsd %xmm5, %ymm5

        xorq    %r14, %r14              /* j = 0 */
        movq    %rsi, %rax
        andq    $-16, %rax
.Lj16:
        cmpq    %rax, %r14
        jae     .Lj4setup
        vmovupd (%r13,%r14,8),   %ymm8
        vmovupd 32(%r13,%r14,8), %ymm9
        vmovupd 64(%r13,%r14,8), %ymm10
        vmovupd 96(%r13,%r14,8), %ymm11
        vmovupd (%r11,%r14,8),   %ymm12
        vmovupd 32(%r11,%r14,8), %ymm13
        vmovupd 64(%r11,%r14,8), %ymm14
        vmovupd 96(%r11,%r14,8), %ymm15
        vmulpd  %ymm5, %ymm8,  %ymm8
        vmulpd  %ymm5, %ymm9,  %ymm9
        vmulpd  %ymm5, %ymm10, %ymm10
        vmulpd  %ymm5, %ymm11, %ymm11
        vaddpd  %ymm12, %ymm8,  %ymm8
        vaddpd  %ymm13, %ymm9,  %ymm9
        vaddpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm15, %ymm11, %ymm11
        vmovupd %ymm8,  (%r11,%r14,8)
        vmovupd %ymm9,  32(%r11,%r14,8)
        vmovupd %ymm10, 64(%r11,%r14,8)
        vmovupd %ymm11, 96(%r11,%r14,8)
        addq    $16, %r14
        jmp     .Lj16
.Lj4setup:
        movq    %rsi, %rax
        andq    $-4, %rax
.Lj4:
        cmpq    %rax, %r14
        jae     .Lj1
        vmovupd (%r13,%r14,8), %ymm8
        vmovupd (%r11,%r14,8), %ymm12
        vmulpd  %ymm5, %ymm8, %ymm8
        vaddpd  %ymm12, %ymm8, %ymm8
        vmovupd %ymm8, (%r11,%r14,8)
        addq    $4, %r14
        jmp     .Lj4
.Lj1:
        cmpq    %rsi, %r14
        jae     .Lj_done
        vmovsd  (%r13,%r14,8), %xmm8
        vmulsd  %xmm5, %xmm8, %xmm8
        vmovsd  (%r11,%r14,8), %xmm12
        vaddsd  %xmm12, %xmm8, %xmm8
        vmovsd  %xmm8, (%r11,%r14,8)
        incq    %r14
        jmp     .Lj1
.Lj_done:
        addq    %r15, %r13              /* Brow += nj*8 */
        incq    %r12
        jmp     .Lk_loop
.Lk_done:

        addq    %r15, %r11              /* Crow += nj*8 */
        leaq    (%rbx,%rdx,8), %rbx     /* Arow += nk*8 */
        incq    %r10
        jmp     .Li_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
