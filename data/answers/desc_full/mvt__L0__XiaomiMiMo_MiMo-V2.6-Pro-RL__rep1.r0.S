/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j];
 *   x2[i] += sum_j A[j*n + i] * y_2[j];
 *
 * A is row-major n x n, x1/x2/y_1/y_2 have n elements.
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses SSE2/AVX/AVX2 only, and calls no other function.
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %r12
        pushq   %r13

        /* Arguments:
           rdi = n     rsi = x1    rdx = x2
           rcx = y_1   r8  = y_2   r9  = A                       */

        /* ============================================================
           x1[i] += sum_j A[i*n + j] * y_1[j]   (A row is contiguous)
           ============================================================ */
        xorl    %r12d, %r12d            /* i = 0                   */
        movq    %r9,   %r13             /* pointer to row i of A   */

.Li_loop:
        cmpq    %rdi, %r12
        jge     .L2

        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator lanes 0..3  */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator lanes 4..7  */
        xorl    %r11d, %r11d            /* j = 0                   */

        /* ---- 8 elements per iteration ---- */
.Li_vec8:
        leaq    8(%r11), %rax
        cmpq    %rdi, %rax
        jg      .Li_vec4
        vmovupd (%r13, %r11, 8), %ymm2
        vmulpd  (%rcx, %r11, 8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r13, %r11, 8), %ymm2
        vmulpd  32(%rcx, %r11, 8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $8, %r11
        jmp     .Li_vec8

        /* ---- up to 4 more elements ---- */
.Li_vec4:
        leaq    4(%r11), %rax
        cmpq    %rdi, %rax
        jg      .Li_red
        vmovupd (%r13, %r11, 8), %ymm2
        vmulpd  (%rcx, %r11, 8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r11

        /* ---- horizontal reduction of ymm0+ymm1 into xmm2 ---- */
.Li_red:
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm3
        vextractf128 $1, %ymm1, %xmm4
        vaddpd  %xmm4, %xmm1, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3     /* 2 partial sums          */
        vpermilpd $1, %xmm3, %xmm4      /* swap the two doubles    */
        vaddsd  %xmm4, %xmm3, %xmm2     /* full sum in xmm2[0]     */

        /* ---- scalar tail (0..3 elements) ---- */
.Li_scal:
        cmpq    %rdi, %r11
        jge     .Li_acc
.Li_scal_loop:
        vmovsd  (%r13, %r11, 8), %xmm3
        vmulsd  (%rcx, %r11, 8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Li_scal_loop

        /* ---- x1[i] += sum ; advance pointers ---- */
.Li_acc:
        vaddsd  (%rsi), %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi                /* x1 ++                   */
        leaq    (%r13, %rdi, 8), %r13   /* row += n doubles        */
        incq    %r12
        jmp     .Li_loop

        /* ============================================================
           x2[i] += sum_j A[j*n + i] * y_2[j]   (A column of i is
           strided, so we loop j outside and vectorize over i).
           Each x2[i] is updated in increasing j order, exactly as
           in the scalar reference.
           ============================================================ */
.L2:
        movq    %r9,   %r13             /* pointer to row j of A   */
        xorl    %r12d, %r12d            /* j = 0                   */

.Lj_loop:
        cmpq    %rdi, %r12
        jge     .Lend

        vbroadcastsd (%r8, %r12, 8), %ymm4   /* y_2[j] broadcast  */
        xorl    %r11d, %r11d            /* i = 0                   */

        /* ---- 8 elements per iteration ---- */
.Lj_vec8:
        leaq    8(%r11), %rax
        cmpq    %rdi, %rax
        jg      .Lj_vec4
        vmovupd (%rdx, %r11, 8), %ymm2
        vmovupd 32(%rdx, %r11, 8), %ymm0
        vmulpd  (%r13, %r11, 8), %ymm4, %ymm3
        vmulpd  32(%r13, %r11, 8), %ymm4, %ymm1
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm2, (%rdx, %r11, 8)
        vmovupd %ymm0, 32(%rdx, %r11, 8)
        addq    $8, %r11
        jmp     .Lj_vec8

        /* ---- up to 4 more elements ---- */
.Lj_vec4:
        leaq    4(%r11), %rax
        cmpq    %rdi, %rax
        jg      .Lj_scal
        vmovupd (%rdx, %r11, 8), %ymm2
        vmulpd  (%r13, %r11, 8), %ymm4, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx, %r11, 8)
        addq    $4, %r11

        /* ---- scalar tail (0..3 elements) ---- */
.Lj_scal:
        cmpq    %rdi, %r11
        jge     .Lj_next
.Lj_scal_loop:
        vmovsd  (%rdx, %r11, 8), %xmm2
        vmulsd  (%r13, %r11, 8), %xmm4, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx, %r11, 8)
        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lj_scal_loop

.Lj_next:
        leaq    (%r13, %rdi, 8), %r13   /* row += n doubles        */
        incq    %r12                    /* j ++                    */
        jmp     .Lj_loop

.Lend:
        vzeroupper
        popq    %r13
        popq    %r12
        ret

        .size   mvt, .-mvt

        .section        .note.GNU-stack,"",@progbits
