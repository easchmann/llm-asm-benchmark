/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * System V AMD64 ABI:
 *   rdi = m   (columns of A)
 *   rsi = n   (rows of A)
 *   rdx = A   (n*m doubles, row-major)
 *   rcx = s   (m doubles, output, A^T * r)
 *   r8  = q   (n doubles, output, A * p)
 *   r9  = p   (m doubles, input)
 *   8(%rsp) = r (n doubles, input)
 *
 * Uses AVX (256-bit) with separate multiply/add, no AVX-512, no calls.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r10 = &r[0]                     */

        movq    %rdi, %r11              /* r11 = m & ~3 (vector bound)     */
        andq    $-4, %r11

        /* ---------- clear s (it is undefined on entry) ---------- */
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax              /* j = 0                           */

.Lclear_vec:
        cmpq    %r11, %rax
        jae     .Lclear_scalar
        vmovupd %ymm0, (%rcx,%rax,8)    /* s[j..j+3] = 0                   */
        addq    $4, %rax
        jmp     .Lclear_vec

.Lclear_scalar:
        cmpq    %rdi, %rax
        jge     .Lclear_done
        movq    $0, (%rcx,%rax,8)       /* s[j] = 0                        */
        addq    $1, %rax
        jmp     .Lclear_scalar

.Lclear_done:

        /* ---------- main loop over the n rows of A ---------- */
.Lrow_loop:
        vpxor   %ymm2, %ymm2, %ymm2     /* dot accumulator = 0             */
        vbroadcastsd (%r10), %ymm3      /* ymm3 = [r[i] r[i] r[i] r[i]]    */

        xorl    %eax, %eax              /* j = 0                           */

        /* ---- vector part: 4 consecutive columns ---- */
.Lvec_loop:
        cmpq    %r11, %rax
        jae     .Lvec_done
        vmovupd   (%rdx,%rax,8), %ymm4          /* A[i][j..j+3]            */
        vmulpd    (%r9,%rax,8), %ymm4, %ymm5    /* * p[j..j+3]             */
        vaddpd    %ymm5, %ymm2, %ymm2           /* acc += A*p              */
        vmulpd    %ymm3, %ymm4, %ymm5           /* * r[i]                  */
        vaddpd    (%rcx,%rax,8), %ymm5, %ymm5   /* s[j..j+3] + A*r[i]      */
        vmovupd   %ymm5, (%rcx,%rax,8)          /* s[j..j+3]  <<=          */
        addq      $4, %rax
        jmp       .Lvec_loop

.Lvec_done:
        /* ---- reduce ymm2 to a scalar in xmm2[0] ---- */
        vextractf128 $1, %ymm2, %xmm5   /* xmm5 = [a2 a3]                  */
        vaddpd      %xmm5, %xmm2, %xmm2 /* xmm2 = [a0+a2  a1+a3]           */
        vunpckhpd   %xmm2, %xmm2, %xmm5 /* xmm5[0] = a1+a3                 */
        vaddsd      %xmm5, %xmm2, %xmm2 /* xmm2[0] = a0+a1+a2+a3           */

        /* ---- scalar tail: m - (m & ~3) elements ---- */
.Lscalar_loop:
        cmpq        %rdi, %rax
        jge         .Lrow_done
        vmovsd      (%rdx,%rax,8), %xmm4         /* A[i][j]                */
        vmulsd      (%r9,%rax,8), %xmm4, %xmm5   /* * p[j]                 */
        vaddsd      %xmm5, %xmm2, %xmm2          /* acc += A[i][j]*p[j]    */
        vmulsd      %xmm3, %xmm4, %xmm5          /* * r[i]                 */
        vaddsd      (%rcx,%rax,8), %xmm5, %xmm5  /* s[j] + A[i][j]*r[i]    */
        vmovsd      %xmm5, (%rcx,%rax,8)         /* s[j] <<=               */
        addq        $1, %rax
        jmp         .Lscalar_loop

.Lrow_done:
        vmovsd      %xmm2, (%r8)                 /* q[i] = row dot p       */
        addq        $8, %r8                      /* next q element          */
        addq        $8, %r10                     /* next r element          */
        leaq        (%rdx,%rdi,8), %rdx          /* A -> next row (8*m)     */
        decq        %rsi                         /* rows left--             */
        jnz         .Lrow_loop

        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
