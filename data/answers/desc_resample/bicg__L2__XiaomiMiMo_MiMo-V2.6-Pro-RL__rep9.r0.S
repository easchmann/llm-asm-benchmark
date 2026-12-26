        .text
        .p2align 4,,15
        .globl  bicg
        .type   bicg, @function
bicg:
        /* args: rdi = m, rsi = n, rdx = A, rcx = s,
                 r8 = q, r9 = p, 7th arg (r) on the stack      */
        pushq   %rbx
        movq    16(%rsp), %rbx              /* rbx = r */

        movq    %rdi, %r11
        salq    $3, %r11                    /* r11 = 8*m = bytes in one row */

        /* ---------------- s <- 0 ---------------- */
        xorl    %r10d, %r10d                /* offset inside s */
        movq    %r11, %rax
        andq    $-32, %rax                  /* bytes covered by full 256-bit stores */
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %rax, %rax
        jz      .Lzs_scalar
        .p2align 4
.Lzs_vec:
        vmovupd %ymm0, (%rcx,%r10)
        addq    $32, %r10
        cmpq    %rax, %r10
        jb      .Lzs_vec
.Lzs_scalar:
        cmpq    %r11, %r10
        jae     .Lrows
        vmovsd  %xmm0, (%rcx,%r10)
        addq    $8, %r10
        jmp     .Lzs_scalar

        /* ---------------- row loop ---------------- */
        .p2align 4
.Lrows:
        /* ymm12 = r[i] broadcast to all four lanes */
        vmovddup (%rbx), %xmm12
        vinsertf128 $1, %xmm12, %ymm12, %ymm12

        /* four dot-product accumulators for q[i] */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorl    %r10d, %r10d                /* column offset (bytes) */
        movq    %r11, %rax
        andq    $-128, %rax                 /* full 16-double blocks */
        testq   %rax, %rax
        jz      .Ltail

        .p2align 4
.Lvec:
        /* row chunk of A */
        vmovupd (%rdx,%r10), %ymm4
        vmovupd 32(%rdx,%r10), %ymm5
        vmovupd 64(%rdx,%r10), %ymm6
        vmovupd 96(%rdx,%r10), %ymm7

        /* matching chunk of p */
        vmovupd (%r9,%r10), %ymm8
        vmovupd 32(%r9,%r10), %ymm9
        vmovupd 64(%r9,%r10), %ymm10
        vmovupd 96(%r9,%r10), %ymm11

        /* q[i] accumulators */
        vmulpd  %ymm8, %ymm4, %ymm8
        vmulpd  %ymm9, %ymm5, %ymm9
        vmulpd  %ymm10, %ymm6, %ymm10
        vmulpd  %ymm11, %ymm7, %ymm11

        vaddpd  %ymm8, %ymm0, %ymm0
        vaddpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        /* current chunk of s */
        vmovupd (%rcx,%r10), %ymm8
        vmovupd 32(%rcx,%r10), %ymm9
        vmovupd 64(%rcx,%r10), %ymm10
        vmovupd 96(%rcx,%r10), %ymm11

        /* s += Arow * r[i] */
        vmulpd  %ymm12, %ymm4, %ymm4
        vmulpd  %ymm12, %ymm5, %ymm5
        vmulpd  %ymm12, %ymm6, %ymm6
        vmulpd  %ymm12, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm9, %ymm9
        vaddpd  %ymm6, %ymm10, %ymm10
        vaddpd  %ymm7, %ymm11, %ymm11

        vmovupd %ymm8, (%rcx,%r10)
        vmovupd %ymm9, 32(%rcx,%r10)
        vmovupd %ymm10, 64(%rcx,%r10)
        vmovupd %ymm11, 96(%rcx,%r10)

        addq    $128, %r10
        cmpq    %rax, %r10
        jb      .Lvec

        /* ------------- scalar tail (0..15 columns) ------------- */
.Ltail:
        vxorpd  %xmm13, %xmm13, %xmm13      /* scalar dot accumulator */
        .p2align 4
.Ltail_loop:
        cmpq    %r11, %r10
        jae     .Lreduce
        vmovsd  (%rdx,%r10), %xmm14         /* a = A[i][j] */
        vmovsd  (%r9,%r10), %xmm15          /* p[j] */
        vmulsd  %xmm15, %xmm14, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13      /* accumulate dot */
        vmulsd  %xmm12, %xmm14, %xmm14      /* a * r[i] */
        vmovsd  (%rcx,%r10), %xmm15         /* s[j] */
        vaddsd  %xmm14, %xmm15, %xmm15
        vmovsd  %xmm15, (%rcx,%r10)
        addq    $8, %r10
        jmp     .Ltail_loop

        /* ------------- reduce q[i] ------------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0         /* xmm0[0] = vector part */
        vaddsd  %xmm13, %xmm0, %xmm0        /* + tail part */
        vmovsd  %xmm0, (%r8)

        addq    $8, %r8                     /* q++ */
        addq    $8, %rbx                    /* r++ */
        addq    %r11, %rdx                  /* A row += m */
        decq    %rsi
        jnz     .Lrows

        vzeroupper
        popq    %rbx
        ret
        .size   bicg, .-bicg
