/* cross_accumulate
 * void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c);
 *
 *   u += K * b       (u[i] += sum_j K[j*n + i] * b[j])
 *   v += K^T * c     (v[j] += sum_i K[j*n + i] * c[i])
 *
 * SysV AMD64: %rdi=b %rsi=v %rdx=n %rcx=K %r8=u %r9=c
 *
 * Note: a YMM register holds 4 doubles (32 bytes), so
 *   - the 16-double block uses 4 YMM accumulators (128 bytes),
 *   - the 4-double block uses 1 YMM accumulator (32 bytes).
 */

        .text
        .globl  cross_accumulate
        .type   cross_accumulate, @function
        .p2align 4

cross_accumulate:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------------- v += K^T c ---------------- */
        /* For each column j: v[j] += dot(column j of K, c). */
        movq    %rcx, %r10          /* walking pointer, start of column j of K */
        movq    %rsi, %r11          /* walking pointer through v               */
        movq    %rdx, %r12          /* number of columns left                  */

.Lcol_loop:
        vxorpd  %ymm0, %ymm0, %ymm0 /* 4 accumulators of 4 lanes each (16 doubles) */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6 /* scalar tail accumulator */

        movq    %r9,  %r14          /* walking pointer through c */
        movq    %rdx, %r13          /* rows left                 */

.Ldot16:                            /* process 16 rows = 4 YMM x 4 doubles */
        cmpq    $16, %r13
        jl      .Ldot4

        vmovupd (%r10),       %ymm4
        vmovupd (%r14),       %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%r10),     %ymm4
        vmovupd 32(%r14),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%r10),     %ymm4
        vmovupd 64(%r14),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%r10),     %ymm4
        vmovupd 96(%r14),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %r10
        addq    $128, %r14
        subq    $16,  %r13
        jmp     .Ldot16

.Ldot4:                             /* process 4 rows = 1 YMM */
        cmpq    $4, %r13
        jl      .Ldot1

        vmovupd (%r10), %ymm4
        vmovupd (%r14), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %r10
        addq    $32, %r14
        subq    $4,  %r13
        jmp     .Ldot4

.Ldot1:                             /* scalar tail: 0..3 rows */
        testq   %r13, %r13
        jz      .Lreduce

        vmovsd  (%r10), %xmm4
        vmovsd  (%r14), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6

        addq    $8, %r10
        addq    $8, %r14
        decq    %r13
        jmp     .Ldot1

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0

        vaddsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        addq    $8,  %r11
        decq    %r12
        jnz     .Lcol_loop

        /* ---------------- u += K b ---------------- */
        /* Row blocks: u[i0:i0+bsize] += sum_j b[j] * K[j*n + i0 : i0+bsize] */
        movq    %rdx, %r14
        shlq    $3,   %r14          /* r14 = 8*n : byte stride between K columns */
        movq    %r8,  %r11          /* walking pointer through u                 */
        movq    %rcx, %r10          /* first row of current block in column 0    */
        movq    %rdx, %rbx          /* rows left                                 */

.Lu_blk16:                          /* 16 rows = 4 YMM */
        cmpq    $16, %rbx
        jl      .Lu_blk4

        vmovupd (%r11),    %ymm0
        vmovupd 32(%r11),  %ymm1
        vmovupd 64(%r11),  %ymm2
        vmovupd 96(%r11),  %ymm3

        movq    %r10, %r13          /* walking pointer through K */
        movq    %rdi, %r12          /* walking pointer through b */
        movq    %rdx, %r15          /* columns left              */

.Lu_blk16_j:
        vbroadcastsd (%r12), %ymm4

        vmulpd  (%r13),    %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%r13),  %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  64(%r13),  %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  96(%r13),  %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $8,   %r12
        addq    %r14, %r13
        decq    %r15
        jnz     .Lu_blk16_j

        vmovupd %ymm0, (%r11)
        vmovupd %ymm1, 32(%r11)
        vmovupd %ymm2, 64(%r11)
        vmovupd %ymm3, 96(%r11)

        addq    $128, %r11
        addq    $128, %r10
        subq    $16,  %rbx
        jmp     .Lu_blk16

.Lu_blk4:                           /* 4 rows = 1 YMM */
        cmpq    $4, %rbx
        jl      .Lu_rows

        vmovupd (%r11), %ymm0

        movq    %r10, %r13
        movq    %rdi, %r12
        movq    %rdx, %r15

.Lu_blk4_j:
        vbroadcastsd (%r12), %ymm4
        vmulpd  (%r13), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        addq    $8,   %r12
        addq    %r14, %r13
        decq    %r15
        jnz     .Lu_blk4_j

        vmovupd %ymm0, (%r11)

        addq    $32, %r11
        addq    $32, %r10
        subq    $4,  %rbx
        jmp     .Lu_blk4

.Lu_rows:                           /* scalar row tail: 0..3 rows */
        testq   %rbx, %rbx
        jz      .Ldone

.Lu_row:
        vxorpd  %xmm0, %xmm0, %xmm0

        movq    %r10, %r13
        movq    %rdi, %r12
        movq    %rdx, %r15

.Lu_row_j:
        vmovsd  (%r13), %xmm1
        vmulsd  (%r12), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $8,   %r12
        addq    %r14, %r13
        decq    %r15
        jnz     .Lu_row_j

        vaddsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        addq    $8, %r11
        addq    $8, %r10
        decq    %rbx
        jnz     .Lu_row

.Ldone:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cross_accumulate, .-cross_accumulate

        .section .note.GNU-stack,"",@progbits
