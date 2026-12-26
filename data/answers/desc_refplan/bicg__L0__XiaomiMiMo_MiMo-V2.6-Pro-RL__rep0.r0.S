/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix, row-major (element (i,j) is A[i*m+j]).
 * s, p have m elements; q, r have n elements.
 *
 * System V AMD64: m=%rdi, n=%rsi, A=%rdx, s=%rcx, q=%r8, p=%r9, r=8(%rsp).
 *
 * Only caller-saved registers are used, so nothing needs to be saved.
 * AVX (256-bit) + scalar SSE2-style encodings; no AVX-512.
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        /* rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  8(%rsp)=r */
        movq    8(%rsp), %r10              /* r10 = r                     */

        movq    %rdi, %r11
        andq    $-4, %r11                  /* r11 = m & ~3  (vector part) */

        /* ---------------- zero s[0 .. m-1] ---------------- */
        xorl    %eax, %eax
        vpxor   %ymm5, %ymm5, %ymm5
.Lzero_vec:
        cmpq    %r11, %rax
        jae     .Lzero_scalar
        vmovupd %ymm5, (%rcx,%rax,8)       /* s[j..j+3] = 0.0             */
        addq    $4, %rax
        jmp     .Lzero_vec

.Lzero_scalar:
        cmpq    %rdi, %rax
        jae     .Lrow_init
        movq    $0, (%rcx,%rax,8)          /* s[j] = 0.0 (all-zero bits)  */
        incq    %rax
        jmp     .Lzero_scalar

        /* ---------------- main loop over rows of A ------- */
        .p2align 4
.Lrow_init:
        vpxor   %ymm2, %ymm2, %ymm2        /* dot accumulator = 0.0       */
        vbroadcastsd (%r10), %ymm3         /* ymm3 = r[i] in every lane   */
        addq    $8, %r10                   /* r++                         */

        xorl    %eax, %eax                 /* j = 0                       */
        .p2align 4
.Lvec:
        cmpq    %r11, %rax
        jae     .Lreduce
        vmovupd (%rdx,%rax,8), %ymm4       /* A[i][j..j+3]               */
        vmovupd (%r9,%rax,8), %ymm5        /* p[j..j+3]                  */
        vmulpd  %ymm3, %ymm4, %ymm6        /* A * r[i]                    */
        vmulpd  %ymm5, %ymm4, %ymm5        /* A * p                       */
        vaddpd  %ymm5, %ymm2, %ymm2        /* dot += A * p                */
        vmovupd (%rcx,%rax,8), %ymm7       /* s[j..j+3]                   */
        vaddpd  %ymm6, %ymm7, %ymm7        /* s += A * r[i]               */
        vmovupd %ymm7, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lvec

        /* reduce ymm2 to a scalar in xmm2[0] */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm5      /* xmm5 = [a2,a3]              */
        vaddpd  %xmm5, %xmm2, %xmm2        /* [a0+a2, a1+a3]              */
        vunpckhpd %xmm2, %xmm2, %xmm5      /* xmm5[0] = a1+a3             */
        vaddsd  %xmm5, %xmm2, %xmm2        /* xmm2[0] = full sum          */

        .p2align 4
.Lscalar:
        cmpq    %rdi, %rax
        jae     .Lrow_end
        vmovsd  (%rdx,%rax,8), %xmm4       /* A[i][j]                     */
        vmulsd  (%r9,%rax,8), %xmm4, %xmm5 /* A * p[j]                    */
        vaddsd  %xmm5, %xmm2, %xmm2        /* dot += A * p[j]             */
        vmulsd  %xmm3, %xmm4, %xmm5        /* A * r[i] (xmm3[0] = r[i])   */
        vmovsd  (%rcx,%rax,8), %xmm7       /* s[j]                        */
        vaddsd  %xmm5, %xmm7, %xmm7        /* s[j] += A * r[i]            */
        vmovsd  %xmm7, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lscalar

.Lrow_end:
        vmovsd  %xmm2, (%r8)               /* q[i] = dot                  */
        addq    $8, %r8                    /* q++                         */
        leaq    (%rdx,%rdi,8), %rdx        /* next row of A (A += m)      */
        decq    %rsi                       /* n--                         */
        jnz     .Lrow_init

        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
