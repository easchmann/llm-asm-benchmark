/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1 += A   * y_1
 *   x2 += A^T * y_2
 *
 * A is n x n row-major.  AVX (256-bit) + VEX.128 / scalar forms of SSE2 only.
 */

        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* keep %rsp 16-byte aligned */

        movq    %rdi, %rbp              /* n     */
        movq    %rsi, %r12              /* x1    */
        movq    %rdx, %r13              /* x2    */
        movq    %rcx, %r14              /* y_1   */
        movq    %r8,  %r15              /* y_2   */
        movq    %r9,  %rbx              /* A     */
        movq    %rbp, %r10
        shlq    $3, %r10                /* stride = 8*n */

        /* ==========================================================
         * PASS 1 :  x1 += A * y_1     (dot product of each row of A)
         * ========================================================== */

        xorq    %rdi, %rdi              /* i0 = 0 (row of block) */
        movq    %rbx, %r11              /* block base = A + stride*i0 */

        .p2align 4
.Lp1_block:
        leaq    4(%rdi), %r9
        cmpq    %rbp, %r9
        jg      .Lp1_row_tail           /* fewer than 4 rows left */

        movq    %r11, %rax              /* p0 = row i0      */
        leaq    (%r11, %r10), %rsi      /* p1 = row i0+1    */
        leaq    (%rsi, %r10), %rcx      /* p2 = row i0+2    */
        leaq    (%rcx, %r10), %rdx      /* p3 = row i0+3    */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        /* -- tail elements (j >= n&~7), 128-bit form, done first -- */
        movq    %rbp, %r8
        andq    $-8, %r8                /* j = n & ~7 */
.Lp1b_tail:
        movq    %rbp, %r9
        subq    %r8, %r9                /* remaining */
        jz      .Lp1b_main
        cmpq    $2, %r9
        jl      .Lp1b_tail1

        vmovupd (%r14, %r8, 8), %xmm4           /* y_1[j], y_1[j+1] */
        vmovupd (%rax, %r8, 8), %xmm6
        vmulpd  %xmm4, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm0, %xmm0
        vmovupd (%rsi, %r8, 8), %xmm6
        vmulpd  %xmm4, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm1, %xmm1
        vmovupd (%rcx, %r8, 8), %xmm6
        vmulpd  %xmm4, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vmovupd (%rdx, %r8, 8), %xmm6
        vmulpd  %xmm4, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm3, %xmm3
        addq    $2, %r8
        jmp     .Lp1b_tail

.Lp1b_tail1:
        vmovsd  (%r14, %r8, 8), %xmm4
        vmovsd  (%rax, %r8, 8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  (%rsi, %r8, 8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm1, %xmm1
        vmovsd  (%rcx, %r8, 8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2
        vmovsd  (%rdx, %r8, 8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3
        /* fall through */

        /* -- main 256-bit loop: j = 0, 8, 16, ... while j < n&~7 -- */
.Lp1b_main:
        xorq    %r8, %r8
        movq    %rbp, %r9
        andq    $-8, %r9
        .p2align 4
.Lp1b_loop:
        cmpq    %r9, %r8
        jge     .Lp1b_reduce

        vmovupd (%r14, %r8, 8), %ymm4
        vmovupd 32(%r14, %r8, 8), %ymm5

        vmovupd (%rax, %r8, 8), %ymm6
        vmovupd 32(%rax, %r8, 8), %ymm7
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm0, %ymm0

        vmovupd (%rsi, %r8, 8), %ymm6
        vmovupd 32(%rsi, %r8, 8), %ymm7
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm1, %ymm1

        vmovupd (%rcx, %r8, 8), %ymm6
        vmovupd 32(%rcx, %r8, 8), %ymm7
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm2, %ymm2

        vmovupd (%rdx, %r8, 8), %ymm6
        vmovupd 32(%rdx, %r8, 8), %ymm7
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm3, %ymm3
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $8, %r8
        jmp     .Lp1b_loop

        /* -- horizontal reduction + update of x1[i0..i0+3] -- */
.Lp1b_reduce:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4            /* xmm4[0] = s0 */

        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm1, %xmm5, %xmm5
        vhaddpd %xmm5, %xmm5, %xmm5            /* xmm5[0] = s1 */

        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm2, %xmm6, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6            /* xmm6[0] = s2 */

        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm3, %xmm7, %xmm7
        vhaddpd %xmm7, %xmm7, %xmm7            /* xmm7[0] = s3 */

        vunpcklpd %xmm5, %xmm4, %xmm8          /* [s0 s1] */
        vunpcklpd %xmm7, %xmm6, %xmm9          /* [s2 s3] */
        vinsertf128 $1, %xmm9, %ymm8, %ymm8

        vmovupd (%r12, %rdi, 8), %ymm10
        vaddpd  %ymm8, %ymm10, %ymm10
        vmovupd %ymm10, (%r12, %rdi, 8)

        leaq    (%r11, %r10, 4), %r11          /* next block base */
        addq    $4, %rdi
        jmp     .Lp1_block

        /* ---- remaining rows: i0 = nb .. n-1 (0..3 rows) ---- */
.Lp1_row_tail:
        cmpq    %rbp, %rdi
        jge     .Lp2
        .p2align 4
.Lp1_row_loop:
        movq    %r11, %rax                      /* A + stride*i */
        vxorpd  %ymm0, %ymm0, %ymm0

        movq    %rbp, %r8
        andq    $-8, %r8
.Lp1r_tail:
        movq    %rbp, %r9
        subq    %r8, %r9
        jz      .Lp1r_main
        cmpq    $2, %r9
        jl      .Lp1r_tail1

        vmovupd (%r14, %r8, 8), %xmm4
        vmovupd (%rax, %r8, 8), %xmm6
        vmulpd  %xmm4, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm0, %xmm0
        addq    $2, %r8
        jmp     .Lp1r_tail

.Lp1r_tail1:
        vmovsd  (%r14, %r8, 8), %xmm4
        vmovsd  (%rax, %r8, 8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0

.Lp1r_main:
        xorq    %r8, %r8
        movq    %rbp, %r9
        andq    $-8, %r9
        .p2align 4
.Lp1r_loop:
        cmpq    %r9, %r8
        jge     .Lp1r_reduce

        vmovupd (%r14, %r8, 8), %ymm4
        vmovupd 32(%r14, %r8, 8), %ymm5
        vmovupd (%rax, %r8, 8), %ymm6
        vmovupd 32(%rax, %r8, 8), %ymm7
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm0, %ymm0
        addq    $8, %r8
        jmp     .Lp1r_loop

.Lp1r_reduce:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4
        vmovsd  (%r12, %rdi, 8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r12, %rdi, 8)

        addq    $1, %rdi
        addq    %r10, %r11
        cmpq    %rbp, %rdi
        jl      .Lp1_row_loop

        /* ==========================================================
         * PASS 2 :  x2 += A^T * y_2
         *        =  for each j:  x2 += y_2[j] * (row j of A)   (axpy)
         * ========================================================== */
.Lp2:
        movq    %rbp, %r9
        andq    $-8, %r9                /* base8 = n & ~7 */
        xorq    %rdi, %rdi              /* j = 0 */
        movq    %rbx, %r11              /* row pointer = A + stride*j */
        .p2align 4
.Lp2_outer:
        cmpq    %rbp, %rdi
        jge     .Ldone

        vbroadcastsd (%r15, %rdi, 8), %ymm15      /* ymm15 = y_2[j] */

        /* -- tail columns i = base8 .. n-1 : 128-bit, done first -- */
        movq    %r9, %r8
.Lp2_tail:
        movq    %rbp, %rax
        subq    %r8, %rax                       /* remaining */
        jz      .Lp2_main
        cmpq    $2, %rax
        jl      .Lp2_tail1

        vmovupd (%r11, %r8, 8), %xmm0
        vmovupd (%r13, %r8, 8), %xmm1
        vmulpd  %xmm15, %xmm0, %xmm0
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%r13, %r8, 8)
        addq    $2, %r8
        jmp     .Lp2_tail

.Lp2_tail1:
        vmovsd  (%r11, %r8, 8), %xmm0
        vmovsd  (%r13, %r8, 8), %xmm1
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13, %r8, 8)

        /* -- main 256-bit loop: i = 0, 8, 16, ... while i < base8 -- */
.Lp2_main:
        xorq    %r8, %r8
        .p2align 4
.Lp2_loop:
        cmpq    %r9, %r8
        jge     .Lp2_next

        vmovupd (%r11, %r8, 8), %ymm0
        vmovupd 32(%r11, %r8, 8), %ymm2
        vmovupd (%r13, %r8, 8), %ymm1
        vmovupd 32(%r13, %r8, 8), %ymm3
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm0, (%r13, %r8, 8)
        vmovupd %ymm2, 32(%r13, %r8, 8)
        addq    $8, %r8
        jmp     .Lp2_loop

.Lp2_next:
        addq    %r10, %r11                       /* next row of A */
        addq    $1, %rdi
        jmp     .Lp2_outer

.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
