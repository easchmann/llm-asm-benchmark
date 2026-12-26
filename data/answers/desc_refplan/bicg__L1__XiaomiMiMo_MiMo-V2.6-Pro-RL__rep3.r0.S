/*
 * bicg(long m, long n, const double *A, double *s, double *q,
 *      const double *p, const double *r)
 *
 * A is n x m, row major: A[i*m + j].
 * s, p have m elements; q, r have n elements.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* System V ABI: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=8(%rsp) */
        movq    8(%rsp), %r10           /* r                                */
        movq    %rdi, %r11              /* r11 = m & -4 (vector length)     */
        andq    $-4, %r11

        vxorpd  %ymm0, %ymm0, %ymm0     /* zero vector                      */

        /* ---- clear s (its initial contents are undefined) ---- */
        xorl    %eax, %eax
        testq   %r11, %r11
        jz      .Lclear_tail
.Lclear_vec:
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lclear_vec
.Lclear_tail:
        cmpq    %rdi, %rax
        jae     .Lrows
        vmovsd  %xmm0, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lclear_tail

        /* ---- main loop over the rows of A ---- */
.Lrows:
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot accumulator for q[i]         */
        vbroadcastsd (%r10), %ymm3      /* r[i] broadcast to 4 lanes        */
        xorl    %eax, %eax              /* j = 0                            */
        testq   %r11, %r11
        jz      .Lreduce

        /* vector part: 4 columns at a time */
.Lvec:
        vmovupd (%rdx,%rax,8), %ymm4    /* A[i][j..j+3]                     */
        vmovupd (%r9,%rax,8),  %ymm5    /* p[j..j+3]                        */
        vmulpd  %ymm5, %ymm4, %ymm5     /* A*p                              */
        vaddpd  %ymm5, %ymm2, %ymm2     /* accumulate dot product           */
        vmulpd  %ymm3, %ymm4, %ymm4     /* A*r[i]                           */
        vmovupd (%rcx,%rax,8), %ymm6    /* s[j..j+3]                        */
        vaddpd  %ymm4, %ymm6, %ymm6
        vmovupd %ymm6, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lvec

        /* horizontal reduction of ymm2 -> xmm0 */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm5   /* [a2,a3]                          */
        vaddpd  %xmm5, %xmm2, %xmm2     /* [a0+a2, a1+a3]                   */
        vpermilpd $1, %xmm2, %xmm5      /* [a1+a3, a0+a2]                   */
        vaddsd  %xmm5, %xmm2, %xmm0     /* total in xmm0[0]                 */

        /* scalar tail: remaining columns */
.Lscal:
        cmpq    %rdi, %rax
        jae     .Lrow_done
        vmovsd  (%rdx,%rax,8), %xmm4    /* A[i][j]                          */
        vmulsd  (%r9,%rax,8), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0     /* dot += A[i][j]*p[j]              */
        vmulsd  (%r10), %xmm4, %xmm5    /* A[i][j]*r[i]                     */
        vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx,%rax,8)    /* s[j] += A[i][j]*r[i]             */
        addq    $1, %rax
        jmp     .Lscal

.Lrow_done:
        vmovsd  %xmm0, (%r8)            /* q[i] = row dot product           */
        addq    $8, %r8                 /* next q element                   */
        addq    $8, %r10                /* next r element                   */
        leaq    (%rdx,%rdi,8), %rdx     /* next row of A (+ 8*m bytes)      */
        decq    %rsi                    /* one fewer row to do              */
        jnz     .Lrow

        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
