/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is n x m row-major; s,p have m elements; q,r have n elements.
 *
 * System V AMD64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
 * Only caller-saved registers are used (no stack frame, no calls).
 * Uses AVX (256-bit) only -- no AVX-512.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r10 = r */

        /* -----------------------------------------------------------
           1) s[j] = 0 for j in [0, m)
           ----------------------------------------------------------- */
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %eax, %eax
        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = m & ~3 */

        .p2align 4
.Lzero_vec:
        cmpq    %r11, %rax
        jge     .Lzero_tail
        vmovupd %ymm1, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vec

.Lzero_tail:
        cmpq    %rdi, %rax
        jge     .Lrows
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero_tail

        /* -----------------------------------------------------------
           2) for each row i of A:
                ymm2   : 4 partial dot products of the row with p
                ymm3   : r[i] broadcast over all lanes
                s[j]  += r[i] * A[i][j]
                q[i]   = sum_j A[i][j] * p[j]
           ----------------------------------------------------------- */
        .p2align 4
.Lrows:
        testq   %rsi, %rsi
        jz      .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2
        vbroadcastsd (%r10), %ymm3      /* r[i] in all 4 lanes */
        xorl    %eax, %eax

        .p2align 4
.Lvec:
        cmpq    %r11, %rax
        jge     .Lreduce
        vmovupd (%rdx,%rax,8), %ymm4    /* A[i][j..j+3]        */
        vmovupd (%rcx,%rax,8), %ymm5    /* s[j..j+3]           */
        vmulpd  %ymm3, %ymm4, %ymm6     /* r[i] * A            */
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx,%rax,8)    /* s[j..j+3] += ...    */
        vmulpd  (%r9,%rax,8), %ymm4, %ymm4  /* A * p          */
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lvec

.Lreduce:                               /* hsum of ymm2 -> xmm4[0] */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm4     /* [s0+s2, s1+s3]      */
        vhaddpd %xmm4, %xmm4, %xmm4     /* both lanes = total  */

        .p2align 4
.Lscalar:
        cmpq    %rdi, %rax
        jge     .Lrow_done
        vmovsd  (%rdx,%rax,8), %xmm5    /* A[i][j]             */
        vmulsd  (%r9,%rax,8), %xmm5, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4     /* sum += A[i][j]*p[j] */
        vmulsd  %xmm3, %xmm5, %xmm5     /* r[i]*A[i][j]        */
        vmovsd  (%rcx,%rax,8), %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx,%rax,8)    /* s[j] += ...         */
        incq    %rax
        jmp     .Lscalar

.Lrow_done:
        vmovsd  %xmm4, (%r8)            /* q[i]                */
        leaq    (%rdx,%rdi,8), %rdx     /* next row of A       */
        addq    $8, %r8                 /* q++                 */
        addq    $8, %r10                /* r++                 */
        decq    %rsi
        jmp     .Lrows

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
