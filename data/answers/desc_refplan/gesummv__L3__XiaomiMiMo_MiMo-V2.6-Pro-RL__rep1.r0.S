/*  gesummv:  y = alpha * (A * x) + beta * (B * x)
 *
 *  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B, double *tmp,
 *               const double *x, double *y);
 *
 *  Arg registers (System V):
 *      rdi = n, xmm0 = alpha, xmm1 = beta
 *      rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        mov     %rdi, %rax
        and     $-4, %rax                 /* rax = n & ~3 (vector trip count) */

        xor     %r10, %r10                /* i = 0 */

.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2       /* sumA */
        vxorpd  %ymm3, %ymm3, %ymm3       /* sumB */

        xor     %r11, %r11                /* j = 0 */
        test    %rax, %rax
        jz      .Lreduce

/* --- vector part: 4 columns per iteration ------------------------------- */
        .p2align 4
.Lvec:
        vmovupd (%r8, %r11, 8), %ymm4     /* x[j..j+3]  (unaligned, safe) */
        vmulpd  (%rsi, %r11, 8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2       /* sumA += A[i][j..j+3] * x */
        vmulpd  (%rdx, %r11, 8), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3       /* sumB += B[i][j..j+3] * x */
        add     $4, %r11
        cmp     %rax, %r11
        jb      .Lvec

/* --- horizontal reduction of both accumulators -------------------------- */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2       /* xmm2 = [a0+a2, a1+a3] */
        vhaddpd %xmm2, %xmm2, %xmm2       /* xmm2[0] = full sum   */

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3       /* xmm3[0] = full sum   */

/* --- scalar part: remaining columns (none if n % 4 == 0) ---------------- */
        .p2align 4
.Lscal:
        cmp     %rdi, %r11
        jge     .Lstore
        vmovsd  (%r8, %r11, 8), %xmm4     /* x[j] */
        vmulsd  (%rsi, %r11, 8), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2       /* sumA += A[i][j] * x[j] */
        vmulsd  (%rdx, %r11, 8), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3       /* sumB += B[i][j] * x[j] */
        inc     %r11
        jmp     .Lscal

/* --- store results and advance to the next row ------------------------- */
.Lstore:
        vmovsd  %xmm2, (%rcx, %r10, 8)    /* tmp[i] = sumA (scratch/intermediate) */
        vmulsd  %xmm0, %xmm2, %xmm4       /* alpha * sumA */
        vmulsd  %xmm1, %xmm3, %xmm5       /* beta  * sumB */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9, %r10, 8)     /* y[i] */

        lea     (%rsi, %rdi, 8), %rsi     /* A -> next row  (+ 8*n bytes) */
        lea     (%rdx, %rdi, 8), %rdx     /* B -> next row  (+ 8*n bytes) */
        inc     %r10
        cmp     %rdi, %r10
        jb      .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
