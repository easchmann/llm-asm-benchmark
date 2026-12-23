/* call-id: 084944 */
/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)
 *
 *   x1 = x1 + A   * y_1
 *   x2 = x2 + A^T * y_2
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Fused formulation (single pass over A, row-major friendly):
 *   for i in 0..n-1:
 *       s = 0
 *       t = y_2[i]
 *       for j in 0..n-1:
 *           a      = A[i*n+j]
 *           s     += a * y_1[j]
 *           x2[j] += a * t
 *       x1[i] += s
 */

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r10              /* n                       */
        movq    %r9,  %r11              /* Arow = A (row pointer)  */
        xorq    %r12, %r12              /* i = 0                   */

        /* byte stride of one matrix row = n*8 */
        movq    %r10, %r13
        shlq    $3,   %r13              /* rowbytes                */

        /* tail loop bound helpers */
        movq    %r10, %r14
        andq    $-4,  %r14              /* n4 = n & ~3 (vector part)*/

.Lrow_loop:
        /* ---- per-row setup ---- */
        vbroadcastsd (%r8,%r12,8), %ymm3   /* ymm3 = y_2[i] (x4)   */
        vxorpd  %ymm0, %ymm0, %ymm0        /* acc0 = 0             */
        vxorpd  %ymm1, %ymm1, %ymm1        /* acc1 = 0             */

        xorq    %rbx, %rbx                 /* j = 0                */

        /* ---------- main unrolled-by-8 vector loop ---------- */
        movq    %r10, %rbp
        andq    $-8,  %rbp                 /* n8 = n & ~7          */
        testq   %rbp, %rbp
        je      .Lvec4_check

.Lvec8_loop:
        /* --- first 4 columns --- */
        vmovupd (%r11,%rbx,8), %ymm4       /* a = A[i][j..j+3]     */
        vmovupd (%rcx,%rbx,8), %ymm5       /* y_1[j..j+3]          */
        vmovupd (%rdx,%rbx,8), %ymm6       /* x2[j..j+3]           */
        vfmadd231pd %ymm4, %ymm5, %ymm0    /* acc0 += a*y_1        */
        vfmadd231pd %ymm4, %ymm3, %ymm6    /* x2  += a*y_2[i]      */
        vmovupd %ymm6, (%rdx,%rbx,8)

        /* --- next 4 columns --- */
        vmovupd 32(%r11,%rbx,8), %ymm7
        vmovupd 32(%rcx,%rbx,8), %ymm8
        vmovupd 32(%rdx,%rbx,8), %ymm9
        vfmadd231pd %ymm7, %ymm8, %ymm1
        vfmadd231pd %ymm7, %ymm3, %ymm9
        vmovupd %ymm9, 32(%rdx,%rbx,8)

        addq    $8, %rbx
        cmpq    %rbp, %rbx
        jb      .Lvec8_loop

.Lvec4_check:
        /* ---------- single 4-wide block (if any) ---------- */
        cmpq    %r14, %rbx
        jae     .Lreduce

.Lvec4_loop:
        vmovupd (%r11,%rbx,8), %ymm4
        vmovupd (%rcx,%rbx,8), %ymm5
        vmovupd (%rdx,%rbx,8), %ymm6
        vfmadd231pd %ymm4, %ymm5, %ymm0
        vfmadd231pd %ymm4, %ymm3, %ymm6
        vmovupd %ymm6, (%rdx,%rbx,8)
        addq    $4, %rbx
        cmpq    %r14, %rbx
        jb      .Lvec4_loop

.Lreduce:
        /* horizontal sum of acc0 + acc1 -> xmm0 (scalar)         */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0        /* xmm0 = s             */

        /* ---------- scalar remainder ---------- */
        cmpq    %r10, %rbx
        jae     .Lstore

        vmovsd  (%r8,%r12,8), %xmm3        /* t = y_2[i]           */
.Lscalar_loop:
        vmovsd  (%r11,%rbx,8), %xmm4       /* a                    */
        vmovsd  (%rcx,%rbx,8), %xmm5       /* y_1[j]               */
        vmovsd  (%rdx,%rbx,8), %xmm6       /* x2[j]                */
        vfmadd231sd %xmm4, %xmm5, %xmm0
        vfmadd231sd %xmm4, %xmm3, %xmm6
        vmovsd  %xmm6, (%rdx,%rbx,8)
        addq    $1, %rbx
        cmpq    %r10, %rbx
        jb      .Lscalar_loop

.Lstore:
        /* x1[i] += s */
        vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r12,8)

        addq    %r13, %r11                 /* Arow += rowbytes     */
        addq    $1,   %r12                 /* ++i                  */
        cmpq    %r10, %r12
        jb      .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Ldone:
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
