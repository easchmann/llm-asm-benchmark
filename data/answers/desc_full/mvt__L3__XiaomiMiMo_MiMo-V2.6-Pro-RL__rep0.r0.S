/*
 *  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A);
 *
 *  A is n x n, row-major:  element (i,j) is A[i*n + j]
 *
 *      x1[i] += sum_j A[i*n + j] * y_1[j]        (x1 += A * y_1)
 *      x2[j] += sum_i A[i*n + j] * y_2[i]        (x2 += A^T * y_2)
 *
 *  System V AMD64:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 *  Registers kept alive for the whole function:
 *      r12 = n          r13 = x1      r14 = x2
 *      r15 = y_1        r8  = y_2     r9  = A
 *      r11 = 8*n (row stride in bytes)
 */

        .text
        .globl  mvt
        .type   mvt, @function

        .p2align 4
mvt:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12                  /* r12 = n                 */
        movq    %rsi, %r13                  /* r13 = x1                */
        movq    %rdx, %r14                  /* r14 = x2                */
        movq    %rcx, %r15                  /* r15 = y_1               */
        /* r8 = y_2, r9 = A are left untouched here                    */

        testq   %r12, %r12
        jle     .Ldone

        movq    %r12, %r11
        shlq    $3, %r11                    /* r11 = 8*n = row stride  */

        /* ============================================================
         *  Phase 1 :  x1 += A * y_1
         *  For each row i: dot product of A[i][*] with y_1 (contiguous,
         *  contiguous) -> 4-wide AVX2 accumulation, scalar remainder.
         * ============================================================ */
        movq    %r12, %rdi                  /* rows left               */
        movq    %r9,  %rsi                  /* A row pointer           */
        movq    %r13, %r10                  /* x1 pointer              */

        .p2align 4
.Lrow1:
        vxorpd  %ymm0, %ymm0, %ymm0        /* accumulator 0           */
        vxorpd  %ymm1, %ymm1, %ymm1        /* accumulator 1           */
        vxorpd  %ymm6, %ymm6, %ymm6        /* scalar remainder acc    */

        movq    %rsi, %rax                  /* a = &A[i][0]            */
        movq    %r15, %rcx                  /* p = y_1                 */
        movq    %r12, %rdx                  /* j counter               */

        cmpq    $8, %rdx
        jb      .Lrow1_v4

        .p2align 4
.Lrow1_v8:
        vmovupd (%rax), %ymm2
        vmovupd (%rcx), %ymm3
        vmovupd 32(%rax), %ymm4
        vmovupd 32(%rcx), %ymm5
        vfmadd231pd %ymm3, %ymm2, %ymm0    /* acc0 += A*y_1           */
        vfmadd231pd %ymm5, %ymm4, %ymm1    /* acc1 += A*y_1           */
        addq    $64, %rax
        addq    $64, %rcx
        subq    $8, %rdx
        cmpq    $8, %rdx
        jae     .Lrow1_v8

.Lrow1_v4:
        cmpq    $4, %rdx
        jb      .Lrow1_scal
        vmovupd (%rax), %ymm2
        vmovupd (%rcx), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %rdx

.Lrow1_scal:
        testq   %rdx, %rdx
        jz      .Lrow1_sum
.Lrow1_scal_loop:
        vmovsd  (%rax), %xmm2
        vmovsd  (%rcx), %xmm3
        vfmadd231sd %xmm3, %xmm2, %xmm6    /* scalar tail             */
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lrow1_scal_loop

.Lrow1_sum:
        /* horizontal reduce ymm0 + ymm1 (+ scalar tail in xmm6)       */
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vunpckhpd   %xmm0, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vaddsd      %xmm6, %xmm0, %xmm0

        vmovsd      (%r10), %xmm7           /* x1[i] += sum            */
        vaddsd      %xmm0, %xmm7, %xmm7
        vmovsd      %xmm7, (%r10)

        addq    %r11, %rsi                  /* next row of A           */
        addq    $8, %r10                    /* next x1 element         */
        decq    %rdi
        jnz     .Lrow1

        /* ============================================================
         *  Phase 2 :  x2 += A^T * y_2
         *  Loop nest: for each row r:  x2[j] += y_2[r] * A[r][j]
         *  (the contributions to every x2[j] come in increasing r,
         *   which is exactly the summation order of the definition).
         *  y_2[r] is broadcast to a full ymm register.
         * ============================================================ */
        movq    %r12, %rdi                  /* rows left               */
        movq    %r9,  %rsi                  /* A row pointer           */
        movq    %r8,  %rcx                  /* y_2 pointer             */

        .p2align 4
.Lrow2:
        vbroadcastsd (%rcx), %ymm7          /* s = y_2[r]              */
        movq    %rsi, %rdx                  /* a = &A[r][0]            */
        movq    %r14, %rax                  /* w = x2                  */
        movq    %r12, %r10                  /* j counter               */

        cmpq    $8, %r10
        jb      .Lrow2_v4

        .p2align 4
.Lrow2_v8:
        vmovupd (%rdx), %ymm2
        vmovupd 32(%rdx), %ymm3
        vmovupd (%rax), %ymm4
        vmovupd 32(%rax), %ymm5
        vfmadd231pd %ymm7, %ymm2, %ymm4    /* x2 += s * A[r][*]       */
        vfmadd231pd %ymm7, %ymm3, %ymm5
        vmovupd %ymm4, (%rax)
        vmovupd %ymm5, 32(%rax)
        addq    $64, %rdx
        addq    $64, %rax
        subq    $8, %r10
        cmpq    $8, %r10
        jae     .Lrow2_v8

.Lrow2_v4:
        cmpq    $4, %r10
        jb      .Lrow2_scal
        vmovupd (%rdx), %ymm2
        vmovupd (%rax), %ymm4
        vfmadd231pd %ymm7, %ymm2, %ymm4
        vmovupd %ymm4, (%rax)
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %r10

.Lrow2_scal:
        testq   %r10, %r10
        jz      .Lrow2_next
.Lrow2_scal_loop:
        vmovsd  (%rdx), %xmm2
        vmovsd  (%rax), %xmm4
        vfmadd231sd %xmm7, %xmm2, %xmm4    /* scalar tail             */
        vmovsd  %xmm4, (%rax)
        addq    $8, %rdx
        addq    $8, %rax
        decq    %r10
        jnz     .Lrow2_scal_loop

.Lrow2_next:
        addq    %r11, %rsi                  /* next row of A           */
        addq    $8, %rcx                    /* next y_2 element        */
        decq    %rdi
        jnz     .Lrow2

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
