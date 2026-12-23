/* ------------------------------------------------------------------ */
/*  mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)                       */
/*                                                                     */
/*  G = (A*B)*(C*D), computed as   E = A*B , F = C*D , G = E*F         */
/*                                                                     */
/*  All matrices are row-major:  (r,c) of a matrix with cMax columns   */
/*  is at base + 8*(r*cMax + c).   Sizes:  A:ni x nk,  B:nk x nj,      */
/*  C:nj x nm,  D:nm x nl.  Scratch: E:ni x nj, F:nj x nl.             */
/*  Output: G:ni x nl.                                                 */
/*                                                                     */
/*  Algorithm:  rank-1 updates along contiguous rows (inner loop is a  */
/*  vectorised  dst[t] += s * src[t] ), the three products done one    */
/*  after the other; E, F and G are zeroed first.                      */
/*                                                                     */
/*  SysV ABI:  ni=%rdi nj=%rsi nk=%rdx nl=%rcx nm=%r8 E=%r9            */
/*  stack:  16(%rbp)=A  24=B  32=F  40=C  48=D  56=G                   */
/* ------------------------------------------------------------------ */

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                    /* 16-byte align; spill at -48(%rbp) */

        movq    %rdi, %r12                  /* ni */
        movq    %rsi, %r13                  /* nj */
        movq    %rdx, %r14                  /* nk */
        movq    %rcx, %r15                  /* nl */
        movq    %r8,  %rbx                  /* nm */
        movq    %r9, -48(%rbp)              /* E */

        vxorpd  %ymm0, %ymm0, %ymm0

        /* =============== zero E : ni*nj doubles ==================== */
        movq    %r12, %rax
        imulq   %r13, %rax                  /* ni*nj */
        movq    -48(%rbp), %rdi             /* E */
        movq    %rax, %rdx
        shrq    $2, %rdx                    /* number of 4-double chunks */
        testq   %rdx, %rdx
        jz      .Lze_vend
.Lze_v:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rdx
        jnz     .Lze_v
.Lze_vend:
        movq    %rax, %rdx
        andq    $3, %rdx                    /* remaining 0..3 elements */
        jz      .Lze_end
.Lze_t:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lze_t
.Lze_end:

        /* =============== zero F : nj*nl doubles ==================== */
        movq    %r13, %rax
        imulq   %r15, %rax                  /* nj*nl */
        movq    32(%rbp), %rdi              /* F */
        movq    %rax, %rdx
        shrq    $2, %rdx
        testq   %rdx, %rdx
        jz      .Lzf_vend
.Lzf_v:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rdx
        jnz     .Lzf_v
.Lzf_vend:
        movq    %rax, %rdx
        andq    $3, %rdx
        jz      .Lzf_end
.Lzf_t:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lzf_t
.Lzf_end:

        /* =============== zero G : ni*nl doubles ==================== */
        movq    %r12, %rax
        imulq   %r15, %rax                  /* ni*nl */
        movq    56(%rbp), %rdi              /* G */
        movq    %rax, %rdx
        shrq    $2, %rdx
        testq   %rdx, %rdx
        jz      .Lzg_vend
.Lzg_v:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rdx
        jnz     .Lzg_v
.Lzg_vend:
        movq    %rax, %rdx
        andq    $3, %rdx
        jz      .Lzg_end
.Lzg_t:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lzg_t
.Lzg_end:

        /* ============================================================ */
        /*  Stage 1:  E = A*B                                           */
        /*    for i: for k:  E[i][*] += A[i][k] * B[k][*]                */
        /* ============================================================ */
        movq    16(%rbp), %rdi              /* pA walk  (A) */
        movq    -48(%rbp), %rsi             /* pE row   (E) */
        movq    %r12, %r9                   /* i counter = ni */
.Li1:
        movq    24(%rbp), %r8               /* pB walk reset to (B) for each i */
        movq    %r14, %r10                  /* k counter = nk */
.Lk1:
        vbroadcastsd (%rdi), %ymm0          /* s = A[i][k] */
        movq    %rsi, %rax                  /* dst row */
        movq    %r8,  %rcx                  /* src row */

        movq    %r13, %rdx                  /* N = nj, rdx = floor(nj/4) */
        shrq    $2, %rdx
        cmpq    $4, %rdx
        jb      .Lk1v1
.Lk1v4:
        vmovupd   (%rax),       %ymm1
        vmovupd   32(%rax),     %ymm3
        vmovupd   64(%rax),     %ymm5
        vmovupd   96(%rax),     %ymm7
        vmovupd   (%rcx),       %ymm2
        vmovupd   32(%rcx),     %ymm4
        vmovupd   64(%rcx),     %ymm6
        vmovupd   96(%rcx),     %ymm8
        vmulpd    %ymm0, %ymm2, %ymm2
        vmulpd    %ymm0, %ymm4, %ymm4
        vmulpd    %ymm0, %ymm6, %ymm6
        vmulpd    %ymm0, %ymm8, %ymm8
        vaddpd    %ymm2, %ymm1, %ymm1
        vaddpd    %ymm4, %ymm3, %ymm3
        vaddpd    %ymm6, %ymm5, %ymm5
        vaddpd    %ymm8, %ymm7, %ymm7
        vmovupd   %ymm1, (%rax)
        vmovupd   %ymm3, 32(%rax)
        vmovupd   %ymm5, 64(%rax)
        vmovupd   %ymm7, 96(%rax)
        addq    $128, %rax
        addq    $128, %rcx
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lk1v4
.Lk1v1:
        testq   %rdx, %rdx
        jz      .Lk1v1e
.Lk1v1l:
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lk1v1l
.Lk1v1e:
        movq    %r13, %rdx
        andq    $3, %rdx
        jz      .Lk1te
.Lk1tl:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lk1tl
.Lk1te:

        addq    $8, %rdi                    /* A row: next k */
        leaq    (%r8,%r13,8), %r8           /* B row: + nj */
        decq    %r10
        jnz     .Lk1
        leaq    (%rsi,%r13,8), %rsi         /* E row: + nj */
        decq    %r9
        jnz     .Li1

        /* ============================================================ */
        /*  Stage 2:  F = C*D                                           */
        /*    for j: for m:  F[j][*] += C[j][m] * D[m][*]                */
        /* ============================================================ */
        movq    40(%rbp), %rdi              /* pC walk  (C) */
        movq    32(%rbp), %rsi              /* pF row   (F) */
        movq    %r13, %r9                   /* j counter = nj */
.Lj2:
        movq    48(%rbp), %r8               /* pD walk reset to (D) for each j */
        movq    %rbx, %r10                  /* m counter = nm */
.Lm2:
        vbroadcastsd (%rdi), %ymm0          /* s = C[j][m] */
        movq    %rsi, %rax
        movq    %r8,  %rcx

        movq    %r15, %rdx                  /* N = nl */
        shrq    $2, %rdx
        cmpq    $4, %rdx
        jb      .Lm2v1
.Lm2v4:
        vmovupd   (%rax),       %ymm1
        vmovupd   32(%rax),     %ymm3
        vmovupd   64(%rax),     %ymm5
        vmovupd   96(%rax),     %ymm7
        vmovupd   (%rcx),       %ymm2
        vmovupd   32(%rcx),     %ymm4
        vmovupd   64(%rcx),     %ymm6
        vmovupd   96(%rcx),     %ymm8
        vmulpd    %ymm0, %ymm2, %ymm2
        vmulpd    %ymm0, %ymm4, %ymm4
        vmulpd    %ymm0, %ymm6, %ymm6
        vmulpd    %ymm0, %ymm8, %ymm8
        vaddpd    %ymm2, %ymm1, %ymm1
        vaddpd    %ymm4, %ymm3, %ymm3
        vaddpd    %ymm6, %ymm5, %ymm5
        vaddpd    %ymm8, %ymm7, %ymm7
        vmovupd   %ymm1, (%rax)
        vmovupd   %ymm3, 32(%rax)
        vmovupd   %ymm5, 64(%rax)
        vmovupd   %ymm7, 96(%rax)
        addq    $128, %rax
        addq    $128, %rcx
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lm2v4
.Lm2v1:
        testq   %rdx, %rdx
        jz      .Lm2v1e
.Lm2v1l:
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lm2v1l
.Lm2v1e:
        movq    %r15, %rdx
        andq    $3, %rdx
        jz      .Lm2te
.Lm2tl:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lm2tl
.Lm2te:

        addq    $8, %rdi                    /* C walk: next m (ends on C[j+1][0]) */
        leaq    (%r8,%r15,8), %r8           /* D row: + nl */
        decq    %r10
        jnz     .Lm2
        leaq    (%rsi,%r15,8), %rsi         /* F row: + nl */
        decq    %r9
        jnz     .Lj2

        /* ============================================================ */
        /*  Stage 3:  G = E*F                                           */
        /*    for i: for j:  G[i][*] += E[i][j] * F[j][*]                */
        /* ============================================================ */
        movq    -48(%rbp), %rdi             /* pE walk  (E) */
        movq    56(%rbp), %rsi              /* pG row   (G) */
        movq    %r12, %r9                   /* i counter = ni */
.Li3:
        movq    32(%rbp), %r8               /* pF walk reset to (F) for each i */
        movq    %r13, %r10                  /* j counter = nj */
.Lj3:
        vbroadcastsd (%rdi), %ymm0          /* s = E[i][j] */
        movq    %rsi, %rax
        movq    %r8,  %rcx

        movq    %r15, %rdx                  /* N = nl */
        shrq    $2, %rdx
        cmpq    $4, %rdx
        jb      .Lj3v1
.Lj3v4:
        vmovupd   (%rax),       %ymm1
        vmovupd   32(%rax),     %ymm3
        vmovupd   64(%rax),     %ymm5
        vmovupd   96(%rax),     %ymm7
        vmovupd   (%rcx),       %ymm2
        vmovupd   32(%rcx),     %ymm4
        vmovupd   64(%rcx),     %ymm6
        vmovupd   96(%rcx),     %ymm8
        vmulpd    %ymm0, %ymm2, %ymm2
        vmulpd    %ymm0, %ymm4, %ymm4
        vmulpd    %ymm0, %ymm6, %ymm6
        vmulpd    %ymm0, %ymm8, %ymm8
        vaddpd    %ymm2, %ymm1, %ymm1
        vaddpd    %ymm4, %ymm3, %ymm3
        vaddpd    %ymm6, %ymm5, %ymm5
        vaddpd    %ymm8, %ymm7, %ymm7
        vmovupd   %ymm1, (%rax)
        vmovupd   %ymm3, 32(%rax)
        vmovupd   %ymm5, 64(%rax)
        vmovupd   %ymm7, 96(%rax)
        addq    $128, %rax
        addq    $128, %rcx
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lj3v4
.Lj3v1:
        testq   %rdx, %rdx
        jz      .Lj3v1e
.Lj3v1l:
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lj3v1l
.Lj3v1e:
        movq    %r15, %rdx
        andq    $3, %rdx
        jz      .Lj3te
.Lj3tl:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lj3tl
.Lj3te:

        addq    $8, %rdi                    /* E walk: next j (ends on E[i+1][0]) */
        leaq    (%r8,%r15,8), %r8           /* F row: + nl */
        decq    %r10
        jnz     .Lj3
        leaq    (%rsi,%r15,8), %rsi         /* G row: + nl */
        decq    %r9
        jnz     .Li3

        /* ======================== epilogue =========================== */
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
