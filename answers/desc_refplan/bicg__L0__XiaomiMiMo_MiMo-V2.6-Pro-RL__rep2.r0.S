/* ------------------------------------------------------------------
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * A is n x m, row major.  Computes
 *      s[j] = sum_i r[i] * A[i*m+j]        (m entries)
 *      q[i] = sum_j A[i*m+j] * p[j]        (n entries)
 *
 * SysV args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=8(%rsp)
 * ------------------------------------------------------------------ */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10              /* r */

        movq    %rdi, %r11
        andq    $-4, %r11                  /* r11 = m & ~3 */

        /* ---------- s[j] = 0.0 for j in [0, m) ---------- */
        vxorps  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lclear_vec:
        cmpq    %r11, %rax
        jge     .Lclear_scalar
        vmovups %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lclear_vec

.Lclear_scalar:
        cmpq    %rdi, %rax
        jge     .Lrows
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lclear_scalar

        /* ---------- row loop ---------- */
.Lrows:
        testq   %rsi, %rsi
        jle     .Ldone

.Lrow:
        /* NOTE: the tail (scalar) part accumulates into xmm1, NOT into
         * xmm2: every VEX-encoded 128-bit instruction zeroes the upper
         * 128 bits of the destination YMM register, which would destroy
         * the packed accumulator ymm2.  The two partial sums are merged
         * when the row is finished. */
        vxorps  %ymm1, %ymm1, %ymm1        /* scalar tail accumulator */
        vxorps  %ymm2, %ymm2, %ymm2        /* packed dot accumulator  */
        vbroadcastsd (%r10), %ymm3         /* r[i] broadcast */
        xorl    %eax, %eax                 /* j = 0 */

        /* vector part: 4 columns per iteration */
.Lvec:
        cmpq    %r11, %rax
        jge     .Lscalar
        vmovupd (%rdx,%rax,8), %ymm4       /* A[i][j..j+3]           */
        vmulpd  (%r9,%rax,8), %ymm4, %ymm5 /* A * p                  */
        vaddpd  %ymm5, %ymm2, %ymm2        /* dot += A*p             */
        vmulpd  %ymm3, %ymm4, %ymm5        /* A * r[i]               */
        vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%rcx,%rax,8)       /* s[j..j+3] += A*r[i]    */
        addq    $4, %rax
        jmp     .Lvec

        /* scalar tail: j in [m & ~3, m) */
.Lscalar:
        cmpq    %rdi, %rax
        jge     .Lreduce
        vmovsd  (%rdx,%rax,8), %xmm4       /* A[i][j]                */
        vmulsd  (%r9,%rax,8), %xmm4, %xmm5 /* A[i][j] * p[j]         */
        vaddsd  %xmm5, %xmm1, %xmm1        /* tail sum               */
        vmulsd  %xmm3, %xmm4, %xmm5        /* A[i][j] * r[i]         */
        vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx,%rax,8)       /* s[j] += ...            */
        incq    %rax
        jmp     .Lscalar

        /* horizontal reduction: q[i] = packed sum + tail sum */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm5      /* xmm5 = [a2, a3]        */
        vaddpd  %xmm5, %xmm2, %xmm2        /* xmm2 = [a0+a2, a1+a3]  */
        vhaddpd %xmm2, %xmm2, %xmm2        /* xmm2 = [sum, sum]      */
        vaddsd  %xmm1, %xmm2, %xmm2        /* add tail accumulator   */
        vmovsd  %xmm2, (%r8)               /* q[i] = ...             */

        /* next row */
        addq    $8, %r8                    /* q++                    */
        addq    $8, %r10                   /* r++                    */
        leaq    (%rdx,%rdi,8), %rdx        /* A += 8*m bytes (one row) */
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
