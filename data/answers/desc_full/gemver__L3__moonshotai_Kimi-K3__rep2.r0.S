/* gemver - x86-64, System V ABI, GNU as (AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Register arguments:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   xmm0 = alpha, xmm1 = beta
 * Stack arguments (relative to entry %rsp):
 *   8 = w, 16 = x, 24 = y, 32 = z
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* stack args: entry offsets + 48 bytes (6 pushes) */
        mov     56(%rsp), %r10          /* w  */
        mov     64(%rsp), %r11          /* x  */
        mov     72(%rsp), %rbx          /* y  */
        mov     80(%rsp), %r12          /* z  */

        vmovapd %xmm0, %xmm8            /* preserve alpha */
        lea     0(,%rdi,8), %r13        /* row stride: 8*n bytes */
        lea     -4(%rdi), %rbp          /* bound for 4-wide loops (n-4) */

/* ------------------------------------------------------------------
 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
        xor     %r15, %r15              /* i = 0 */
        mov     %rsi, %rax              /* row pointer */
.Lp1_i:
        cmp     %rdi, %r15
        jae     .Lp1_done
        vbroadcastsd (%rdx,%r15,8), %ymm2   /* u1[i] in all lanes */
        vbroadcastsd (%r8,%r15,8), %ymm3    /* u2[i] in all lanes */
        xor     %r14, %r14              /* j = 0 */
.Lp1_v:
        cmp     %rbp, %r14
        jg      .Lp1_s
        vmovupd (%rax,%r14,8), %ymm0
        vmovupd (%rcx,%r14,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1[j..j+3] */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd (%r9,%r14,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4         /* u2[i]*v2[j..j+3] */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rax,%r14,8)
        add     $4, %r14
        jmp     .Lp1_v
.Lp1_s:                                 /* scalar tail */
        cmp     %rdi, %r14
        jae     .Lp1_inext
        vmovsd  (%rax,%r14,8), %xmm0
        vmovsd  (%rcx,%r14,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  (%r9,%r14,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%r14,8)
        inc     %r14
        jmp     .Lp1_s
.Lp1_inext:
        add     %r13, %rax              /* next row */
        inc     %r15
        jmp     .Lp1_i
.Lp1_done:

/* ------------------------------------------------------------------
 * Phase 2a: x[j] += z[j]
 * ------------------------------------------------------------------ */
        xor     %r14, %r14
.Lp2a_v:
        cmp     %rbp, %r14
        jg      .Lp2a_s
        vmovupd (%r11,%r14,8), %ymm0
        vaddpd  (%r12,%r14,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r14,8)
        add     $4, %r14
        jmp     .Lp2a_v
.Lp2a_s:
        cmp     %rdi, %r14
        jae     .Lp2a_done
        vmovsd  (%r11,%r14,8), %xmm0
        vaddsd  (%r12,%r14,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r14,8)
        inc     %r14
        jmp     .Lp2a_s
.Lp2a_done:

/* ------------------------------------------------------------------
 * Phase 2b: x[j] += beta * sum_i A[i][j]*y[i]   (i.e. x += beta*A^T*y)
 * ------------------------------------------------------------------ */
        vbroadcastsd %xmm1, %ymm5       /* beta in all lanes */
        xor     %r15, %r15
        mov     %rsi, %rax
.Lp2b_i:
        cmp     %rdi, %r15
        jae     .Lp2b_done
        vbroadcastsd (%rbx,%r15,8), %ymm4
        vmulpd  %ymm5, %ymm4, %ymm4         /* beta*y[i] in all lanes */
        xor     %r14, %r14
.Lp2b_v:
        cmp     %rbp, %r14
        jg      .Lp2b_s
        vmovupd (%r11,%r14,8), %ymm0
        vmovupd (%rax,%r14,8), %ymm6
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r14,8)
        add     $4, %r14
        jmp     .Lp2b_v
.Lp2b_s:
        cmp     %rdi, %r14
        jae     .Lp2b_inext
        vmovsd  (%r11,%r14,8), %xmm0
        vmovsd  (%rax,%r14,8), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r14,8)
        inc     %r14
        jmp     .Lp2b_s
.Lp2b_inext:
        add     %r13, %rax
        inc     %r15
        jmp     .Lp2b_i
.Lp2b_done:

/* ------------------------------------------------------------------
 * Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]   (i.e. w += alpha*A*x)
 * ------------------------------------------------------------------ */
        xor     %r15, %r15
        mov     %rsi, %rax
.Lp3_i:
        cmp     %rdi, %r15
        jae     .Lp3_done
        vxorpd  %ymm6, %ymm6, %ymm6         /* accumulator = 0 */
        xor     %r14, %r14
.Lp3_v:
        cmp     %rbp, %r14
        jg      .Lp3_hsum
        vmovupd (%rax,%r14,8), %ymm0
        vmulpd  (%r11,%r14,8), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6
        add     $4, %r14
        jmp     .Lp3_v
.Lp3_hsum:                              /* horizontal sum of ymm6 */
        vextractf128 $1, %ymm6, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6         /* scalar sum in xmm6[0] */
.Lp3_s:
        cmp     %rdi, %r14
        jae     .Lp3_store
        vmovsd  (%rax,%r14,8), %xmm0
        vmulsd  (%r11,%r14,8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        inc     %r14
        jmp     .Lp3_s
.Lp3_store:
        vmulsd  %xmm8, %xmm6, %xmm6         /* alpha * dot */
        vaddsd  (%r10,%r15,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r10,%r15,8)
        add     %r13, %rax
        inc     %r15
        jmp     .Lp3_i
.Lp3_done:

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
