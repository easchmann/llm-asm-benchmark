/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * Computes  y = alpha * A * x + beta * B * x   (A, B are n x n, row major)
 *
 * System V AMD64 argument registers:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Register map inside the loop:
 *   rdi  = n (constant)
 *   rsi  = pointer to the current row of A   (advances by 8*n)
 *   rdx  = pointer to the current row of B   (advances by 8*n)
 *   rcx  = tmp base, r8 = x base, r9 = y base
 *   r10  = row index i
 *   r11  = column index j
 *   rax  = n & -4   (number of columns handled by the AVX loop)
 *   ymm2 = partial sums of A*x, ymm3 = partial sums of B*x
 *   ymm4 = x vector / scalar x[j], ymm5 = scratch
 *   xmm0, xmm1 = alpha, beta (kept unchanged)
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        mov     %rdi, %rax              /* rax = n                */
        and     $-4, %rax               /* rax = n & -4           */
        xor     %r10, %r10              /* i = 0                  */

        .p2align 4
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* clear accumulators     */
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %r11, %r11              /* j = 0                  */

        /* ---- AVX part: 4 columns at a time -------------------------------- */
        .p2align 4
.Lvec:
        cmp     %rax, %r11
        jae     .Lvec_done
        vmovupd (%r8,%r11,8), %ymm4                     /* ymm4 = x[j..j+3] */
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5             /* A row * x        */
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm5             /* B row * x        */
        vaddpd  %ymm5, %ymm3, %ymm3
        add     $4, %r11
        jmp     .Lvec

        /* ---- horizontal reduction of ymm2 / ymm3 ------------------------- */
.Lvec_done:
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2      /* xmm2 = sumA = A[i,0:n] * x     */

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3      /* xmm3 = sumB = B[i,0:n] * x     */

        /* ---- scalar remainder (n % 4 columns) --------------------------- */
        .p2align 4
.Lsca:
        cmp     %rdi, %r11
        jae     .Lsca_done
        vmovsd  (%r8,%r11,8), %xmm4      /* x[j]                           */
        vmovsd  (%rsi,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2      /* sumA += A[i][j] * x[j]         */
        vmovsd  (%rdx,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3      /* sumB += B[i][j] * x[j]         */
        inc     %r11
        jmp     .Lsca

        /* ---- store results and advance to the next row ------------------ */
.Lsca_done:
        vmovsd  %xmm2, (%rcx,%r10,8)     /* tmp[i] = sumA                  */
        vmulsd  %xmm0, %xmm2, %xmm2      /* alpha * sumA                   */
        vmulsd  %xmm1, %xmm3, %xmm3      /* beta  * sumB                   */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r10,8)      /* y[i] = alpha*sumA + beta*sumB  */

        lea     (%rsi,%rdi,8), %rsi      /* next row of A                  */
        lea     (%rdx,%rdi,8), %rdx      /* next row of B                  */
        inc     %r10
        cmp     %rdi, %r10
        jb      .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
