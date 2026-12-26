/*
 * trmm: for i = 0 .. m-1 (ascending):
 *         for j = 0 .. n-1:
 *           B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
 *
 * A is m x m, unit lower triangular (only entries below the diagonal used);
 * B is m x n, in/out.  Row-major, 8-byte doubles.
 *
 * System V: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
 * No calls, no alignment assumptions, AVX (VEX.256) only.
 *
 * Register map:
 *   r14 = 8*m (A row stride)    r15 = 8*n (B row stride)
 *   r8  = rows remaining        r11 = k trip count (m-1-i)
 *   rbx = &A[i+1][i]            r13 = &B[i][0]
 *   r9  = column index j        r10 = walking &A[k][i]
 *   r12 = walking &B[k][j]      rax = k counter / scratch pointer
 *   rbp = k counter in scalar tail
 *   ymm15 = alpha splat         ymm4 = broadcast of A[k][i]
 *   ymm9-ymm12 = accumulators   ymm5-ymm8 = temporaries
 *   xmm0 = alpha                xmm1, xmm3 = scalar acc / temp
 *
 * Bug fix vs. previous version: alpha arrives in xmm0 and is needed by the
 * scalar tail, but ymm0 was used as a vector accumulator, trashing alpha and
 * corrupting every scalar-tail column (exactly the failing element counts).
 * Vector accumulators now live in ymm9-ymm12; xmm0 and ymm15 are never
 * written after the prologue.
 */
        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r14
        shl     $3, %r14                /* r14 = 8*m = A row stride (bytes) */
        mov     %rsi, %r15
        shl     $3, %r15                /* r15 = 8*n = B row stride (bytes) */

        /* ymm15 = [alpha, alpha, alpha, alpha]; xmm0 itself is preserved */
        vunpcklpd %xmm0, %xmm0, %xmm15
        vinsertf128 $1, %xmm15, %ymm15, %ymm15

        mov     %rdi, %r8               /* rows remaining = m */
        lea     -1(%rdi), %r11          /* k trip count = m-1-i */
        lea     (%rdx,%r14), %rbx       /* rbx = &A[i+1][i]   (i = 0) */
        mov     %rcx, %r13              /* r13 = &B[i][0] */

.Lrow_loop:
        xor     %r9d, %r9d              /* j = 0 */

        /* ---------------- 16-wide column blocks ---------------- */
.Lcol16:
        lea     -16(%rsi), %rax         /* bound = n-16 (signed, may be < 0) */
        cmp     %rax, %r9
        jg      .Lcol4                  /* while j <= n-16 do a 16-block */
        vxorpd  %ymm9, %ymm9, %ymm9     /* four accumulators, alpha untouched */
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12
        mov     %rbx, %r10              /* &A[i+1][i], walks by 8m */
        lea     (%r13,%r9,8), %r12
        add     %r15, %r12              /* &B[i+1][j], walks by 8n */
        mov     %r11, %rax              /* k down-counter */
        test    %rax, %rax
        jz      .Lcol16_fin
.Lcol16_k:
        vbroadcastsd (%r10), %ymm4      /* A[k][i] splat */
        vmulpd  (%r12), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm9, %ymm9
        vmulpd  32(%r12), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm10, %ymm10
        vmulpd  64(%r12), %ymm4, %ymm7
        vaddpd  %ymm7, %ymm11, %ymm11
        vmulpd  96(%r12), %ymm4, %ymm8
        vaddpd  %ymm8, %ymm12, %ymm12
        add     %r14, %r10
        add     %r15, %r12
        dec     %rax
        jnz     .Lcol16_k
.Lcol16_fin:
        lea     (%r13,%r9,8), %rax      /* &B[i][j] */
        vmovupd (%rax), %ymm5
        vaddpd  %ymm9, %ymm5, %ymm5     /* B[i][j] + sum */
        vmulpd  %ymm15, %ymm5, %ymm5    /* * alpha */
        vmovupd %ymm5, (%rax)
        vmovupd 32(%rax), %ymm6
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vmovupd %ymm6, 32(%rax)
        vmovupd 64(%rax), %ymm7
        vaddpd  %ymm11, %ymm7, %ymm7
        vmulpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 64(%rax)
        vmovupd 96(%rax), %ymm8
        vaddpd  %ymm12, %ymm8, %ymm8
        vmulpd  %ymm15, %ymm8, %ymm8
        vmovupd %ymm8, 96(%rax)
        add     $16, %r9
        jmp     .Lcol16

        /* ---------------- 4-wide column blocks ---------------- */
.Lcol4:
        lea     -4(%rsi), %rax          /* bound = n-4 (signed) */
        cmp     %rax, %r9
        jg      .Lcol1                  /* while j <= n-4 do a 4-block */
        vxorpd  %ymm9, %ymm9, %ymm9
        mov     %rbx, %r10
        lea     (%r13,%r9,8), %r12
        add     %r15, %r12
        mov     %r11, %rax
        test    %rax, %rax
        jz      .Lcol4_fin
.Lcol4_k:
        vbroadcastsd (%r10), %ymm4
        vmulpd  (%r12), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm9, %ymm9
        add     %r14, %r10
        add     %r15, %r12
        dec     %rax
        jnz     .Lcol4_k
.Lcol4_fin:
        lea     (%r13,%r9,8), %rax
        vmovupd (%rax), %ymm5
        vaddpd  %ymm9, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vmovupd %ymm5, (%rax)
        add     $4, %r9
        jmp     .Lcol4

        /* ---------------- scalar tail (n % 4 columns) ---------------- */
.Lcol1:
        cmp     %rsi, %r9
        jge     .Lrow_bottom            /* done when j >= n */
        lea     (%r13,%r9,8), %rax      /* rax = &B[i][j] */
        mov     %rbx, %r10              /* &A[i+1][i], walks by 8m */
        lea     (%rax,%r15), %r12       /* &B[i+1][j], walks by 8n */
        mov     %r11, %rbp              /* k down-counter */
        vxorpd  %xmm1, %xmm1, %xmm1     /* acc = 0 */
        test    %rbp, %rbp
        jz      .Lcol1_fin
.Lcol1_k:
        vmovsd  (%r12), %xmm3
        vmulsd  (%r10), %xmm3, %xmm3    /* A[k][i] * B[k][j] */
        vaddsd  %xmm3, %xmm1, %xmm1
        add     %r14, %r10
        add     %r15, %r12
        dec     %rbp
        jnz     .Lcol1_k
.Lcol1_fin:
        vmovsd  (%rax), %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1     /* B[i][j] + sum */
        vmulsd  %xmm0, %xmm1, %xmm1     /* * alpha (xmm0 never clobbered) */
        vmovsd  %xmm1, (%rax)
        inc     %r9
        jmp     .Lcol1

.Lrow_bottom:
        add     %r15, %r13              /* &B[i+1][0] */
        lea     8(%rbx,%r14,1), %rbx    /* &A[i+2][i+1] = old + 8m + 8 */
        dec     %r11                    /* one fewer k for the next row */
        dec     %r8
        jnz     .Lrow_loop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
