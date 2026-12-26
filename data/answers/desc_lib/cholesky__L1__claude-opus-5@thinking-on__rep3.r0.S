/* cholesky: in-place lower-triangular Cholesky factorization
 *
 *   long cholesky(long n, double *A);
 *
 *   n  -> %rdi
 *   A  -> %rsi   (row-major, element (i,j) at A[i*n+j])
 *
 * returns 0 on success, j+1 if column j is not positive definite.
 *
 * x86-64 System V, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

        .text
        .globl  cholesky
        .type   cholesky, @function

/* ------------------------------------------------------------------ *
 * DOTP:  %xmm0 (scalar) = sum_{k=0}^{len-1} p[k]*q[k]
 *
 *   in:  %rcx = p, %rdx = q, %r8 = len (>= 0)
 *   clobbers: %rax, %r9, %ymm0-%ymm7
 *   preserves: %rbx,%rbp,%r12-%r15,%rcx,%rdx,%r8,%r10,%r11,%xmm8+
 * ------------------------------------------------------------------ */
.macro  DOTP
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        xorl    %r9d, %r9d                  /* k = 0 */

        /* ---- main loop: 16 doubles per iteration ---- */
        mov     %r8, %rax
        sub     $16, %rax                   /* rax = len - 16 */
        js      .Ld16e\@
.Ld16\@:
        vmovupd   (%rcx,%r9,8), %ymm4
        vmovupd 32(%rcx,%r9,8), %ymm5
        vmovupd 64(%rcx,%r9,8), %ymm6
        vmovupd 96(%rcx,%r9,8), %ymm7
        vmulpd    (%rdx,%r9,8), %ymm4, %ymm4
        vmulpd  32(%rdx,%r9,8), %ymm5, %ymm5
        vmulpd  64(%rdx,%r9,8), %ymm6, %ymm6
        vmulpd  96(%rdx,%r9,8), %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $16, %r9
        cmp     %r9, %rax
        jge     .Ld16\@
.Ld16e\@:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* ---- 4 doubles per iteration ---- */
        mov     %r8, %rax
        sub     $4, %rax                    /* rax = len - 4 */
        cmp     %r9, %rax
        jl      .Ld4e\@
.Ld4\@:
        vmovupd (%rcx,%r9,8), %ymm4
        vmulpd  (%rdx,%r9,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $4, %r9
        cmp     %r9, %rax
        jge     .Ld4\@
.Ld4e\@:
        /* ---- horizontal reduction ---- */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        /* ---- scalar tail ---- */
        cmp     %r8, %r9
        jge     .Ld1e\@
.Ld1\@:
        vmovsd  (%rcx,%r9,8), %xmm4
        vmulsd  (%rdx,%r9,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        add     $1, %r9
        cmp     %r8, %r9
        jl      .Ld1\@
.Ld1e\@:
.endm

/* ------------------------------------------------------------------ */
cholesky:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx                  /* n */
        mov     %rsi, %rbp                  /* A */
        test    %rbx, %rbx
        jle     .Lret0

        xorl    %r12d, %r12d                /* j = 0           */
        mov     %rbp, %r13                  /* r13 = &A[j][0]  */

.Ljloop:
        /* d = A[j][j] - sum_{k<j} A[j][k]^2 */
        mov     %r13, %rcx
        mov     %r13, %rdx
        mov     %r12, %r8
        DOTP

        vmovsd  (%r13,%r12,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1         /* d */
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm1                /* d vs 0.0 */
        jbe     .Lfail                      /* also taken if unordered (NaN) */

        vsqrtsd %xmm1, %xmm1, %xmm8         /* s = sqrt(d) */
        vmovsd  %xmm8, (%r13,%r12,8)

        lea     (%r13,%rbx,8), %r14         /* &A[j+1][0] */
        lea     1(%r12), %r15               /* i = j+1    */

.Liloop:
        cmp     %rbx, %r15
        jge     .Lidone

        mov     %r14, %rcx                  /* row i */
        mov     %r13, %rdx                  /* row j */
        mov     %r12, %r8                   /* len = j */
        DOTP

        vmovsd  (%r14,%r12,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vdivsd  %xmm8, %xmm1, %xmm1         /* / s */
        vmovsd  %xmm1, (%r14,%r12,8)

        lea     (%r14,%rbx,8), %r14
        add     $1, %r15
        jmp     .Liloop

.Lidone:
        lea     (%r13,%rbx,8), %r13         /* advance to row j+1 */
        add     $1, %r12
        cmp     %rbx, %r12
        jl      .Ljloop

.Lret0:
        xorl    %eax, %eax
        jmp     .Lepi

.Lfail:
        lea     1(%r12), %rax

.Lepi:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   cholesky, .-cholesky
        .section        .note.GNU-stack,"",@progbits
