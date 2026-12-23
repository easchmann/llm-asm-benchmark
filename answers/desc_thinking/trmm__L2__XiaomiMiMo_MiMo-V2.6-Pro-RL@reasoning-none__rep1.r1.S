/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes B = alpha * A^T * B, where A is m x m unit lower triangular
 * (ones on diagonal, strictly lower part stored) and B is m x n row-major.
 *
 * A^T is unit upper triangular, so:
 *   (A^T B)[i,j] = B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j]
 *
 * Algorithm (rows processed top to bottom):
 *   for i = 0 .. m-1:
 *     B[i,:] *= alpha
 *     for k = i+1 .. m-1:
 *       a_ki = alpha * A[k,i]
 *       B[i,:] += a_ki * B[k,:]   (B[k,:] still unscaled)
 *
 * This yields B[i,j] = alpha * (A^T B)[i,j].
 */

        .text
        .globl trmm
        .type trmm, @function
trmm:
        /* System V AMD64 ABI:
         *   rdi = m
         *   rsi = n
         *   xmm0 = alpha
         *   rdx = A
         *   rcx = B
         */
        mov     %rdx, %r10              /* r10 = A */
        mov     %rcx, %r11              /* r11 = B */
        xor     %r8, %r8                /* r8 = i */

.Li_loop:
        cmp     %rdi, %r8
        jge     .Ldone

        /* r9 = &B[i*n] */
        mov     %r8, %rax
        imul    %rsi, %rax
        lea     (%r11, %rax, 8), %r9

        /* ---- Scale row i by alpha ---- */
        /* ymm1 = [alpha, alpha, alpha, alpha] */
        vmovddup %xmm0, %xmm1
        vinsertf128 $1, %xmm1, %ymm1, %ymm1

        mov     %rsi, %rdx              /* rdx = n */
        mov     %r9, %r13               /* r13 = running ptr */

        mov     %rdx, %rcx
        shr     $2, %rcx                /* rcx = n / 4 */
        test    %rcx, %rcx
        jz      .Lscale_scalar

.Lscale_vec:
        vmovupd (%r13), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13)
        add     $32, %r13
        dec     %rcx
        jnz     .Lscale_vec

        and     $3, %rdx

.Lscale_scalar:
        test    %rdx, %rdx
        jz      .Lscale_done

.Lscale_scalar_loop:
        vmovsd  (%r13), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13)
        add     $8, %r13
        dec     %rdx
        jnz     .Lscale_scalar_loop

.Lscale_done:

        /* ---- Accumulate: for k = i+1 .. m-1 ---- */
        lea     1(%r8), %r12            /* r12 = k */

.Lk_loop:
        cmp     %rdi, %r12
        jge     .Lk_done

        /* a_ki = alpha * A[k*m + i] */
        mov     %r12, %rax
        imul    %rdi, %rax              /* k * m */
        add     %r8, %rax               /* k*m + i */
        vmovsd  (%r10, %rax, 8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2     /* a_ki */
        vbroadcastsd %xmm2, %ymm2

        /* r13 = &B[k*n] */
        mov     %r12, %rax
        imul    %rsi, %rax
        lea     (%r11, %rax, 8), %r13

        /* Inner column loop */
        mov     %r9, %rax               /* rax = running ptr on row i */
        mov     %rsi, %rdx              /* rdx = n */

        mov     %rdx, %rcx
        shr     $2, %rcx
        test    %rcx, %rcx
        jz      .Lacc_scalar

.Lacc_vec:
        vmovupd (%rax), %ymm3
        vmovupd (%r13), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rax)
        add     $32, %rax
        add     $32, %r13
        dec     %rcx
        jnz     .Lacc_vec

        and     $3, %rdx

.Lacc_scalar:
        test    %rdx, %rdx
        jz      .Lacc_done

.Lacc_scalar_loop:
        vmovsd  (%rax), %xmm3
        vmovsd  (%r13), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rax)
        add     $8, %rax
        add     $8, %r13
        dec     %rdx
        jnz     .Lacc_scalar_loop

.Lacc_done:
        inc     %r12
        jmp     .Lk_loop

.Lk_done:
        inc     %r8
        jmp     .Li_loop

.Ldone:
        vzeroupper
        ret

        .size trmm, .-trmm
