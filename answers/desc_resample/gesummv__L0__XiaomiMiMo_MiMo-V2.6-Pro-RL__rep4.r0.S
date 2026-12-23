/* gesummv(long n, double alpha, double beta,
 *         const double *A, const double *B,
 *         double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * y[i] = alpha * (sum_j A[i*n+j]*x[j]) + beta * (sum_j B[i*n+j]*x[j])
 * tmp[i] = sum_j A[i*n+j]*x[j]
 *
 * The two dot products for a row are evaluated in a single pass over j so
 * that x[] is loaded only once.  The inner loop works on 16 columns at a
 * time with 4 x 4 partial sums of packed doubles (AVX, 256 bit); the
 * leftovers (n & 15) are finished with a scalar loop.
 *
 * Only caller saved registers are used, so no prologue/epilogue is needed.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        test    %rdi, %rdi
        jle     .Ldone
        mov     %rdi, %r11              /* rows left */

        .p2align 4
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* partial sums of A[i,*] * x */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6     /* partial sums of B[i,*] * x */
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9

        mov     %rdi, %rax
        and     $-16, %rax              /* n & ~15 */
        xor     %r10d, %r10d            /* j = 0 */
        test    %rax, %rax
        jz      .Lreduce

        .p2align 4
.Lbig:
        vmovupd (%r8,%r10,8),   %ymm12  /* x[j..j+3]   */
        vmovupd 32(%r8,%r10,8), %ymm13  /* x[j+4..]    */
        vmovupd 64(%r8,%r10,8), %ymm14  /* x[j+8..]    */
        vmovupd 96(%r8,%r10,8), %ymm15  /* x[j+12..]   */

        vmulpd  (%rsi,%r10,8),   %ymm12, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmulpd  32(%rsi,%r10,8), %ymm13, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmulpd  64(%rsi,%r10,8), %ymm14, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4
        vmulpd  96(%rsi,%r10,8), %ymm15, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5

        vmulpd  (%rdx,%r10,8),   %ymm12, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  32(%rdx,%r10,8), %ymm13, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        vmulpd  64(%rdx,%r10,8), %ymm14, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vmulpd  96(%rdx,%r10,8), %ymm15, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9

        add     $16, %r10
        cmp     %rax, %r10
        jb      .Lbig

        .p2align 4
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2     /* 4 lane partials of A*x */
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm6, %ymm6     /* 4 lane partials of B*x */

        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     /* xmm2 = sum of 16-wide part (A) */

        vextractf128 $1, %ymm6, %xmm3
        vaddpd  %xmm3, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6     /* xmm6 = sum of 16-wide part (B) */

        mov     %rdi, %rax
        and     $15, %rax               /* remaining columns */
        test    %rax, %rax
        jz      .Lfinish

        .p2align 4
.Ltail:
        vmovsd  (%rsi,%r10,8), %xmm4
        vmulsd  (%r8,%r10,8),  %xmm4, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%rdx,%r10,8), %xmm5
        vmulsd  (%r8,%r10,8),  %xmm5, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6
        inc     %r10
        dec     %rax
        jnz     .Ltail

.Lfinish:
        vmovsd  %xmm2, (%rcx)           /* tmp[i] = sum_j A[i*n+j]*x[j] */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * tmp[i] */
        vmulsd  %xmm1, %xmm6, %xmm6     /* beta  * sum_j B[i*n+j]*x[j] */
        vaddsd  %xmm6, %xmm2, %xmm2     /* alpha*tmp[i] + beta*y[i] */
        vmovsd  %xmm2, (%r9)            /* y[i] = result */

        add     $8, %rcx                /* tmp++ */
        add     $8, %r9                 /* y++   */
        lea     (%rsi,%rdi,8), %rsi     /* next A row */
        lea     (%rdx,%rdi,8), %rdx     /* next B row */
        dec     %r11
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
