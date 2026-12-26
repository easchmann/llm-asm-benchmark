/*
 * bicg(m, n, A, s, q, p, r)
 *
 *   q[i] = sum_{j=0..m-1} A[i*m + j] * p[j]      (i = 0 .. n-1)
 *   s[j] = sum_{i=0..n-1} A[i*m + j] * r[i]      (j = 0 .. m-1)
 *
 * A is stored row-major as an n x m matrix, s/p have m elements,
 * q/r have n elements.  s and q are outputs only, so they are
 * cleared first and then accumulated.
 *
 * System V AMD64 ABI arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *   r   = 16(%rsp)  (7th argument, on the stack)
 *
 * Single pass over A:  every row is used to both update the
 * running dot product for q[i] and to update the vector s
 * with a broadcast of r[i].
 *
 * GNU assembler, AT&T syntax, SSE2/AVX (no AVX-512).
 */

        .section .note.GNU-stack,"",@progbits

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    16(%rsp), %r11          /* r  (7th argument)       */

        /* ------------------------------------------------------- */
        /*  s = 0  (m doubles, base %rcx)                            */
        /* ------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
        movq    %rdi, %r10
        shrq    $2, %r10                /* m / 4   full ymm stores */
        testq   %r10, %r10
        je      .Lzs_tail
.Lzs_vec:
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        decq    %r10
        jne     .Lzs_vec
.Lzs_tail:
        cmpq    %rdi, %rax
        jae     .Lzs_done
.Lzs_s:
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lzs_s
.Lzs_done:

        /* ------------------------------------------------------- */
        /*  q = 0  (n doubles, base %r8)                             */
        /* ------------------------------------------------------- */
        xorq    %rax, %rax
        movq    %rsi, %r10
        shrq    $2, %r10                /* n / 4   full ymm stores */
        testq   %r10, %r10
        je      .Lzq_tail
.Lzq_vec:
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        decq    %r10
        jne     .Lzq_vec
.Lzq_tail:
        cmpq    %rsi, %rax
        jae     .Lzq_done
.Lzq_s:
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lzq_s
.Lzq_done:

        /* ------------------------------------------------------- */
        /*  main loop over the rows  i = 0 .. n-1                    */
        /*  %rdx = A row pointer,  %r11 = r pointer,  %r8 = q ptr    */
        /*  %rcx = s base,  %r9 = p base,  %rdi = m                  */
        /* ------------------------------------------------------- */
        .p2align 4
.Lrows:
        xorq    %r10, %r10              /* j = 0                   */
        vxorpd  %ymm8, %ymm8, %ymm8     /* dot accumulators        */
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %xmm12, %xmm12, %xmm12  /* leftover dot fractions  */
        vbroadcastsd (%r11), %ymm4      /* r[i] in all 4 lanes     */
        vmovsd  (%r11), %xmm13          /* r[i] scalar copy        */

        movq    %rdi, %rax
        shrq    $3, %rax                /* m / 8 (8 doubles/iter)  */
        testq   %rax, %rax
        je      .Ltail

        .p2align 4
.Linner:
        vmovupd (%rdx,%r10,8), %ymm0    /* A row  j .. j+3         */
        vmovupd 32(%rdx,%r10,8), %ymm1  /* A row  j+4 .. j+7       */
        vmovupd (%r9,%r10,8), %ymm2     /* p  j .. j+3             */
        vmovupd 32(%r9,%r10,8), %ymm3   /* p  j+4 .. j+7           */

        vmulpd  %ymm2, %ymm0, %ymm5     /* A * p  (for q)          */
        vmulpd  %ymm3, %ymm1, %ymm6
        vaddpd  %ymm5, %ymm8, %ymm8
        vaddpd  %ymm6, %ymm9, %ymm9

        vmulpd  %ymm4, %ymm0, %ymm5     /* A * r[i]  (for s)       */
        vmulpd  %ymm4, %ymm1, %ymm6
        vaddpd  (%rcx,%r10,8), %ymm5, %ymm5
        vaddpd  32(%rcx,%r10,8), %ymm6, %ymm6
        vmovupd %ymm5, (%rcx,%r10,8)
        vmovupd %ymm6, 32(%rcx,%r10,8)

        addq    $8, %r10
        decq    %rax
        jne     .Linner

        /* ------------------------------------------------------- */
        /*  scalar tail, m - 8*(m/8) elements                        */
        /* ------------------------------------------------------- */
        .p2align 4
.Ltail:
        cmpq    %rdi, %r10
        jae     .Lqsum
        vmovsd  (%rdx,%r10,8), %xmm0    /* A[i,j]                  */
        vmovsd  (%r9,%r10,8), %xmm1     /* p[j]                    */
        vmulsd  %xmm1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm12, %xmm12   /* q contribution          */
        vmulsd  %xmm13, %xmm0, %xmm3    /* A[i,j] * r[i]           */
        vaddsd  (%rcx,%r10,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%r10,8)    /* s[j] += ...             */
        incq    %r10
        jmp     .Ltail

        /* ------------------------------------------------------- */
        /*  horizontal sum -> q[i]                                   */
        /* ------------------------------------------------------- */
.Lqsum:
        vaddpd  %ymm9, %ymm8, %ymm0     /* 4 partial sums          */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* both lanes = total      */
        vaddsd  %xmm12, %xmm0, %xmm0    /* plus scalar leftovers   */
        vmovsd  %xmm0, (%r8)

        leaq    (%rdx,%rdi,8), %rdx     /* next row of A           */
        addq    $8, %r8                 /* next q[i]               */
        addq    $8, %r11                /* next r[i]               */
        decq    %rsi
        jne     .Lrows

        vzeroupper
        ret
        .size   bicg, .-bicg
