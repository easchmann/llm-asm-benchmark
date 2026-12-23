        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        # ---------------- prologue ----------------
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %r9                 /* spill E -> 0(%rsp) */
        # stack: 0=E 8=r15 16=r14 24=r13 32=r12 40=rbp 48=rbx
        #        56=ret 64=A 72=B 80=F 88=C 96=D 104=G

        movq    %rdi, %r12          /* ni */
        movq    %rsi, %r13          /* nj */
        movq    %rdx, %r14          /* nk */
        movq    %rcx, %r15          /* nl */
        movq    %r8,  %rbx          /* nm */

        /* =================================================================
           Phase 1 : E (ni x nj) = A (ni x nk) * B (nk x nj)
           Orow = E, Ybase = B, Xrow = A, M = ni, K = nk, N = nj
           ================================================================= */
        movq    (%rsp),   %rdx      /* Orow = E */
        movq    72(%rsp), %r8       /* Ybase = B */
        movq    64(%rsp), %r9       /* Xrow  = A */
        movq    %r12, %rdi          /* rows  = ni */
        movq    %r14, %rsi
        shlq    $3, %rsi            /* Xr = 8*nk */
        movq    %r13, %rbp
        shlq    $3, %rbp            /* Sr = 8*nj */

.L1_row:
        xorq    %r10, %r10          /* coff = 0 */

.L1_b8:
        movq    %rbp, %r11
        subq    %r10, %r11          /* remaining bytes in row */
        cmpq    $64, %r11
        jb      .L1_b4
        movq    %r9, %rax                       /* xptr = Xrow */
        leaq    (%r8,%r10), %rcx                /* yptr = Ybase + coff */
        movq    %rsi, %r11
        shrq    $3, %r11                        /* kcnt = K */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.L1_k8:
        vbroadcastsd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L1_k8
        vmovupd %ymm0, (%rdx,%r10)
        vmovupd %ymm1, 32(%rdx,%r10)
        addq    $64, %r10
        jmp     .L1_b8

.L1_b4:
        cmpq    $32, %r11
        jb      .L1_b2
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
.L1_k4:
        vbroadcastsd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L1_k4
        vmovupd %ymm0, (%rdx,%r10)
        addq    $32, %r10

.L1_b2:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $16, %r11
        jb      .L1_b1
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %xmm0, %xmm0, %xmm0
.L1_k2:
        vmovsd  (%rax), %xmm2
        vmovddup %xmm2, %xmm2          /* broadcast scalar into both lanes */
        vmulpd  (%rcx), %xmm2, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L1_k2
        vmovupd %xmm0, (%rdx,%r10)
        addq    $16, %r10

.L1_b1:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $8, %r11
        jb      .L1_end
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %xmm0, %xmm0, %xmm0
.L1_k1:
        vmovsd  (%rax), %xmm2
        vmulsd  (%rcx), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L1_k1
        vmovsd  %xmm0, (%rdx,%r10)

.L1_end:
        addq    %rsi, %r9           /* Xrow += Xr */
        addq    %rbp, %rdx          /* Orow += Sr */
        decq    %rdi
        jnz     .L1_row

        /* =================================================================
           Phase 2 : F (nj x nl) = C (nj x nm) * D (nm x nl)
           Orow = F, Ybase = D, Xrow = C, M = nj, K = nm, N = nl
           ================================================================= */
        movq    80(%rsp), %rdx      /* Orow = F */
        movq    96(%rsp), %r8       /* Ybase = D */
        movq    88(%rsp), %r9       /* Xrow  = C */
        movq    %r13, %rdi          /* rows  = nj */
        movq    %rbx, %rsi
        shlq    $3, %rsi            /* Xr = 8*nm */
        movq    %r15, %rbp
        shlq    $3, %rbp            /* Sr = 8*nl */

.L2_row:
        xorq    %r10, %r10

.L2_b8:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $64, %r11
        jb      .L2_b4
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.L2_k8:
        vbroadcastsd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L2_k8
        vmovupd %ymm0, (%rdx,%r10)
        vmovupd %ymm1, 32(%rdx,%r10)
        addq    $64, %r10
        jmp     .L2_b8

.L2_b4:
        cmpq    $32, %r11
        jb      .L2_b2
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
.L2_k4:
        vbroadcastsd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L2_k4
        vmovupd %ymm0, (%rdx,%r10)
        addq    $32, %r10

.L2_b2:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $16, %r11
        jb      .L2_b1
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %xmm0, %xmm0, %xmm0
.L2_k2:
        vmovsd  (%rax), %xmm2
        vmovddup %xmm2, %xmm2
        vmulpd  (%rcx), %xmm2, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L2_k2
        vmovupd %xmm0, (%rdx,%r10)
        addq    $16, %r10

.L2_b1:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $8, %r11
        jb      .L2_end
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %xmm0, %xmm0, %xmm0
.L2_k1:
        vmovsd  (%rax), %xmm2
        vmulsd  (%rcx), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L2_k1
        vmovsd  %xmm0, (%rdx,%r10)

.L2_end:
        addq    %rsi, %r9
        addq    %rbp, %rdx
        decq    %rdi
        jnz     .L2_row

        /* =================================================================
           Phase 3 : G (ni x nl) = E (ni x nj) * F (nj x nl)
           Orow = G, Ybase = F, Xrow = E, M = ni, K = nj, N = nl
           ================================================================= */
        movq    104(%rsp), %rdx     /* Orow = G */
        movq    80(%rsp),  %r8      /* Ybase = F */
        movq    (%rsp),    %r9      /* Xrow  = E */
        movq    %r12, %rdi          /* rows  = ni */
        movq    %r13, %rsi
        shlq    $3, %rsi            /* Xr = 8*nj */
        movq    %r15, %rbp
        shlq    $3, %rbp            /* Sr = 8*nl */

.L3_row:
        xorq    %r10, %r10

.L3_b8:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $64, %r11
        jb      .L3_b4
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.L3_k8:
        vbroadcastsd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L3_k8
        vmovupd %ymm0, (%rdx,%r10)
        vmovupd %ymm1, 32(%rdx,%r10)
        addq    $64, %r10
        jmp     .L3_b8

.L3_b4:
        cmpq    $32, %r11
        jb      .L3_b2
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
.L3_k4:
        vbroadcastsd (%rax), %ymm2
        vmulpd  (%rcx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L3_k4
        vmovupd %ymm0, (%rdx,%r10)
        addq    $32, %r10

.L3_b2:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $16, %r11
        jb      .L3_b1
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %xmm0, %xmm0, %xmm0
.L3_k2:
        vmovsd  (%rax), %xmm2
        vmovddup %xmm2, %xmm2
        vmulpd  (%rcx), %xmm2, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L3_k2
        vmovupd %xmm0, (%rdx,%r10)
        addq    $16, %r10

.L3_b1:
        movq    %rbp, %r11
        subq    %r10, %r11
        cmpq    $8, %r11
        jb      .L3_end
        movq    %r9, %rax
        leaq    (%r8,%r10), %rcx
        movq    %rsi, %r11
        shrq    $3, %r11
        vxorpd  %xmm0, %xmm0, %xmm0
.L3_k1:
        vmovsd  (%rax), %xmm2
        vmulsd  (%rcx), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbp, %rcx
        decq    %r11
        jnz     .L3_k1
        vmovsd  %xmm0, (%rdx,%r10)

.L3_end:
        addq    %rsi, %r9
        addq    %rbp, %rdx
        decq    %rdi
        jnz     .L3_row

        /* ---------------- epilogue ---------------- */
        addq    $8, %rsp            /* drop spilled E */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size   mm3, .-mm3
