/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * x1 += A * y_1
 * x2 += A^T * y_2
 *
 * A is n x n, row-major.
 * System V AMD64: n=%rdi, x1=%rsi, x2=%rdx, y_1=%rcx, y_2=%r8, A=%r9
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        testq   %rdi, %rdi
        jz      .Lreturn

        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & -4 : vector column bound */
        movq    %rdi, %r10              /* r10 = rows still to do           */

.Lrow:
        /* ---- start of row i --------------------------------------- */
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot accumulator (4 lanes)       */
        vbroadcastsd (%r8), %ymm3       /* y_2[i] in all lanes             */
        xorq    %r11, %r11              /* j = 0                           */

        testq   %rax, %rax
        jz      .Lvec_done

.Lvec:                                  /* j = 0,4,8,... < n & -4          */
        vmovupd (%r9,%r11,8),  %ymm0    /* A[i][j .. j+3]                  */
        vmovupd (%rcx,%r11,8), %ymm1    /* y_1[j .. j+3]                   */
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2     /* dot += A * y_1 chunk            */

        vmovupd (%rdx,%r11,8), %ymm4    /* x2[j .. j+3]                    */
        vmulpd  %ymm3, %ymm0, %ymm0     /* A chunk * y_2[i]                */
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%r11,8)    /* x2 += ...                       */

        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lvec

.Lvec_done:
        /* reduce the four lanes into xmm2[0]                           */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2

        /* ---- scalar tail: columns n&-4 .. n-1 ---------------------- */
.Lsca:
        cmpq    %rdi, %r11
        jae     .Lsca_done

        vmovsd  (%r9,%r11,8),  %xmm0    /* A[i][j]                        */
        vmovsd  (%rcx,%r11,8), %xmm1    /* y_1[j]                         */
        vmulsd  %xmm1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2     /* dot += A[i][j]*y_1[j]          */

        vmovsd  (%rdx,%r11,8), %xmm4    /* x2[j]                          */
        vmulsd  %xmm3, %xmm0, %xmm0     /* A[i][j]*y_2[i]                 */
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%r11,8)

        incq    %r11
        jmp     .Lsca

.Lsca_done:
        /* x1[i] += dot product                                         */
        vmovsd  (%rsi), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi)

        /* ---- next row ---------------------------------------------- */
        addq    $8, %rsi                /* x1++                           */
        addq    $8, %r8                 /* y_2++                          */
        leaq    (%r9,%rdi,8), %r9       /* A row pointer += 8*n           */

        decq    %r10
        jnz     .Lrow

.Lreturn:
        vzeroupper
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
