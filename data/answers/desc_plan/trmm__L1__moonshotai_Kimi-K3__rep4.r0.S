/*
 * trmm: B = alpha * tril_unit(A) * B   (A unit lower triangular, m x m; B m x n)
 *
 *   for i = 0 .. m-1 (ascending):
 *     for j = 0 .. n-1:
 *       B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
 *
 * System V: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
 * Row-major, 8-byte doubles.  No alignment assumed, no calls made.
 *
 * Note on plan deviation: six callee-saved registers are saved (rbp added);
 * rbp is needed as the inner k-counter in the scalar tail, since all other
 * GPRs are occupied there.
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
        shl     $3, %r14                /* r14 = 8*m  = A row stride (bytes) */
        mov     %rsi, %r15
        shl     $3, %r15                /* r15 = 8*n  = B row stride (bytes) */

        /* ymm15 = [alpha, alpha, alpha, alpha]; xmm0 keeps alpha for scalar tail */
        vunpcklpd %xmm0, %xmm0, %xmm15
        vinsertf128 $1, %xmm15, %ymm15, %ymm15

        mov     %rdi, %r8               /* r8  = rows remaining (m down to 1) */
        lea     -1(%rdi), %r11          /* r11 = k trip count = m-1-i          */
        lea     (%rdx,%r14), %rbx       /* rbx = &A[i+1][i]  (i = 0 initially) */
        mov     %rcx, %r13              /* r13 = &B[i][0]                      */

.Lrow_loop:
        xor     %r9d, %r9d              /* r9 = j = 0 */

        /* ---------------- 16-wide column blocks ---------------- */
.Lcol16:
        lea     -16(%rsi), %rax         /* bound n-16 (may be negative) */
        cmp     %rax, %r9
        jg      .Lcol4                  /* stop when j > n-16, signed */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        mov     %rbx, %r10              /* r10 walks down A column: &A[k][i] */
        lea     (%r13,%r9,8), %r12
        add     %r15, %r12              /* r12 walks down B column: &B[k][j] */
        mov     %r11, %rax              /* k down-counter */
        test    %rax, %rax
        jz      .Lcol16_fin
.Lcol16_k:
        vbroadcastsd (%r10), %ymm4      /* A[k][i] splat */
        vmulpd  (%r12), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%r12), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  64(%r12), %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  96(%r12), %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        add     %r14, %r10
        add     %r15, %r12
        dec     %rax
        jnz     .Lcol16_k
.Lcol16_fin:
        lea     (%r13,%r9,8), %rax      /* &B[i][j] */
        vmovupd (%rax), %ymm5
        vaddpd  %ymm0, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vmovupd %ymm5, (%rax)
        vmovupd 32(%rax), %ymm6
        vaddpd  %ymm1, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vmovupd %ymm6, 32(%rax)
        vmovupd 64(%rax), %ymm7
        vaddpd  %ymm2, %ymm7, %ymm7
        vmulpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 64(%rax)
        vmovupd 96(%rax), %ymm8
        vaddpd  %ymm3, %ymm8, %ymm8
        vmulpd  %ymm15, %ymm8, %ymm8
        vmovupd %ymm8, 96(%rax)
        add     $16, %r9
        jmp     .Lcol16

        /* ---------------- 4-wide column blocks ---------------- */
.Lcol4:
        lea     -4(%rsi), %rax          /* bound n-4 (may be negative) */
        cmp     %rax, %r9
        jg      .Lcol1                  /* stop when j > n-4, signed */
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %rbx, %r10
        lea     (%r13,%r9,8), %r12
        add     %r15, %r12
        mov     %r11, %rax
        test    %rax, %rax
        jz      .Lcol4_fin
.Lcol4_k:
        vbroadcastsd (%r10), %ymm4
        vmulpd  (%r12), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        add     %r14, %r10
        add     %r15, %r12
        dec     %rax
        jnz     .Lcol4_k
.Lcol4_fin:
        lea     (%r13,%r9,8), %rax
        vmovupd (%rax), %ymm5
        vaddpd  %ymm0, %ymm5, %ymm5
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
        vmulsd  %xmm0, %xmm1, %xmm1     /* * alpha */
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
