/* syrk: C = alpha*A*A^T + beta*C  (lower triangle only, j <= i)
 *
 *   void syrk(long n, long m, double alpha, double beta,
 *             double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 *   C is n x n row-major, A is n x m row-major.
 *   C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]   for j <= i
 *
 * SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Lret                   /* n <= 0 : nothing to do */
        test    %rsi, %rsi
        jle     .Lret_zero_m            /* m <= 0 : only scale by beta */

        lea     0(,%rsi,8), %r14        /* r14 = m*8  (row stride of A) */
        lea     0(,%rdi,8), %r15        /* r15 = n*8  (row stride of C) */

        xor     %r8d, %r8d              /* i = 0 */
        mov     %rcx, %r9               /* Ai = A        */
        mov     %rdx, %r10              /* Ci = C        */

/* ---------------- loop over i ---------------- */
.Louter:
        xor     %r11d, %r11d            /* j = 0 */
        mov     %rcx, %rbx              /* Aj = A */

/* ---------------- loop over j (0 .. i) ---------------- */
.Linner:
        /* ---- dot product: sum_{k<m} Ai[k]*Aj[k] ---- */
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5

        xor     %r12d, %r12d            /* k = 0 */

        mov     %rsi, %r13
        and     $-16, %r13              /* m & ~15 */
        cmp     %r13, %r12
        jae     .Ldot16_done
.Ldot16:
        vmovupd   (%r9,%r12,8), %ymm6
        vmulpd    (%rbx,%r12,8), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm2, %ymm2

        vmovupd 32(%r9,%r12,8), %ymm7
        vmulpd  32(%rbx,%r12,8), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm3, %ymm3

        vmovupd 64(%r9,%r12,8), %ymm6
        vmulpd  64(%rbx,%r12,8), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm4, %ymm4

        vmovupd 96(%r9,%r12,8), %ymm7
        vmulpd  96(%rbx,%r12,8), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm5, %ymm5

        add     $16, %r12
        cmp     %r13, %r12
        jb      .Ldot16
.Ldot16_done:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        /* 4-wide remainder */
        mov     %rsi, %r13
        and     $-4, %r13               /* m & ~3 */
        cmp     %r13, %r12
        jae     .Ldot4_done
.Ldot4:
        vmovupd   (%r9,%r12,8), %ymm6
        vmulpd    (%rbx,%r12,8), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm2, %ymm2
        add     $4, %r12
        cmp     %r13, %r12
        jb      .Ldot4
.Ldot4_done:
        /* horizontal sum of ymm2 -> xmm2 (scalar) */
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2

        /* scalar tail */
        cmp     %rsi, %r12
        jae     .Ldot_done
.Ldot1:
        vmovsd  (%r9,%r12,8), %xmm6
        vmulsd  (%rbx,%r12,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2
        inc     %r12
        cmp     %rsi, %r12
        jb      .Ldot1
.Ldot_done:

        /* C[i*n+j] = alpha*dot + beta*C[i*n+j] */
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r10,%r11,8), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r11,8)

        add     %r14, %rbx              /* Aj += m */
        inc     %r11                    /* j++ */
        cmp     %r8, %r11
        jbe     .Linner

        add     %r14, %r9               /* Ai += m */
        add     %r15, %r10              /* Ci += n */
        inc     %r8                     /* i++ */
        cmp     %rdi, %r8
        jb      .Louter

.Lret:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

/* m <= 0 : the sum is empty, so just C = beta*C on the lower triangle */
.Lret_zero_m:
        lea     0(,%rdi,8), %r15
        xor     %r8d, %r8d
        mov     %rdx, %r10
.Lz_outer:
        xor     %r11d, %r11d
.Lz_inner:
        vmovsd  (%r10,%r11,8), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vmovsd  %xmm6, (%r10,%r11,8)
        inc     %r11
        cmp     %r8, %r11
        jbe     .Lz_inner
        add     %r15, %r10
        inc     %r8
        cmp     %rdi, %r8
        jb      .Lz_outer
        jmp     .Lret

        .size   syrk, .-syrk
        .section        .note.GNU-stack,"",@progbits
