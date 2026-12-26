/*
 * syrk — C = alpha * A * A^T + beta * C on the lower triangle (including the
 * diagonal) of the row-major n x n matrix C.  Entries with j > i are left
 * unchanged.
 *
 *   for i in [0, n):
 *     for j in [0, i]:
 *       C[i*n+j] = alpha * (sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]) + beta * C[i*n+j]
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * System V AMD64 argument registers:
 *   n     -> rdi
 *   m     -> rsi
 *   alpha -> xmm0
 *   beta  -> xmm1
 *   C     -> rdx
 *   A     -> rcx
 *
 * Dot products are computed with AVX (four independent 4-lane accumulators),
 * with a scalar loop for the remainder.  Only AVX/SSE scalar VEX instructions
 * are used (no AVX-512), and no function is called.
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        endbr64
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp                /* keep rsp 16-byte aligned */

        /* Save arguments in callee-saved registers. */
        mov     %rdi, %r12              /* r12 = n */
        mov     %rsi, %r13              /* r13 = m */
        mov     %rdx, %r14              /* r14 = C */
        mov     %rcx, %r15              /* r15 = A */
        vmovapd %xmm0, %xmm8            /* xmm8 = alpha */
        vmovapd %xmm1, %xmm9            /* xmm9 = beta */

        mov     %r13, %r9
        shl     $3, %r9                 /* r9 = 8*m : byte stride of an A row */

        xor     %ebx, %ebx              /* i = 0 */
        mov     %r15, %rbp              /* rbp -> A row i */

.Lrow_loop:
        /* rcx -> C[i][0] = C + (i*n)*8 */
        mov     %rbx, %rax
        imul    %r12, %rax              /* rax = i*n */
        lea     (%r14,%rax,8), %rcx

        mov     %r15, %r11              /* r11 -> A row j, starting at j = 0 */
        lea     1(%rbx), %rdx           /* rdx = number of j values = i+1 */

.Lcol_loop:
        /* ---- dot = sum_k A[row_i][k] * A[row_j][k], k = 0 .. m-1 ---- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator 1 */
        vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator 2 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator 3 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar accumulator for the tail */
        mov     %rbp, %r10              /* r10 walks A row i */
        mov     %r11, %rax              /* rax walks A row j */
        mov     %r13, %r8               /* r8 = m (elements remaining) */

.Ldot16:
        cmp     $16, %r8
        jb      .Ldot_rem
        vmovupd 0(%r10),  %ymm4
        vmovupd 0(%rax),  %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm4
        vmovupd 32(%rax), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%r10), %ymm4
        vmovupd 64(%rax), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%r10), %ymm4
        vmovupd 96(%rax), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        add     $128, %r10
        add     $128, %rax
        sub     $16, %r8
        jnz     .Ldot16

.Ldot_rem:
        test    %r8, %r8
        jz      .Ldot_fin
.Ldot_scalar:
        vmovsd  (%r10), %xmm4
        vmulsd  (%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        add     $8, %r10
        add     $8, %rax
        dec     %r8
        jnz     .Ldot_scalar

.Ldot_fin:
        /* Horizontal reduction of the four vector accumulators. */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* complete dot product in xmm0 */
        vaddsd  %xmm6, %xmm0, %xmm0     /* add scalar-tail partial sum */

        /* C[i][j] = alpha * dot + beta * C[i][j] */
        vmulsd  %xmm8, %xmm0, %xmm0     /* alpha * dot */
        vmovsd  (%rcx), %xmm5           /* old C[i][j] */
        vmulsd  %xmm9, %xmm5, %xmm5     /* beta * old value */
        vaddsd  %xmm5, %xmm0, %xmm0     /* alpha*dot + beta*C */
        vmovsd  %xmm0, (%rcx)           /* store the update */

        add     $8, %rcx                /* next element of C row i */
        add     %r9, %r11               /* r11 -> A row j+1 */
        dec     %rdx
        jnz     .Lcol_loop

        add     %r9, %rbp               /* rbp -> A row i+1 */
        inc     %rbx
        cmp     %r12, %rbx
        jb      .Lrow_loop

        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
