/* mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 *   E = A * B   (ni x nk) x (nk x nj)   -- scratch
 *   F = C * D   (nj x nm) x (nm x nl)   -- scratch
 *   G = E * F   (ni x nj) x (nj x nl)   -- output
 *
 * All matrices are row-major: element (i,j) of a matrix with c columns
 * lives at index i*c + j.  E and F may be used as scratch.  No arrays
 * overlap.  Every size is >= 1.
 *
 * x86-64 System V ABI, AT&T syntax, GNU assembler.  AVX/AVX2 only,
 * no AVX-512, no function calls.
 *
 * Register roles while one stage runs:
 *   r12 = base of left  operand L
 *   r13 = base of right operand R
 *   r14 = base of output       O
 *   r15 = sL = 8*K              (row stride of L, bytes)
 *   rbx = sR = sO = 8*cols      (row stride of R and O, bytes)
 *
 * Stack slots addressed off %rbp:
 *   -48 ni   -56 nj   -64 nk   -72 nl   -80 nm   -88 E
 *   -96 rows (current stage)   -104 cols   -112 K
 *   -120 row counter   -128 column counter
 *   -136 rows&~3   -144 cols&~7   -152 cols&~3
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 * MMSTAGE lp, rp, op, nrow, ncol, kdim
 *   computes  O = L * R  with O : nrow x ncol, L : nrow x kdim,
 *   R : kdim x ncol, all row-major.
 *   Every argument must be a memory operand with NO comma inside
 *   (e.g. 16(%rbp), -88(%rbp)), and the call must stay on one line.
 * ------------------------------------------------------------------ */
        .macro  MMSTAGE lp, rp, op, nrow, ncol, kdim

        movq    \lp,    %r12
        movq    \rp,    %r13
        movq    \op,    %r14
        movq    \nrow,  %rax
        movq    %rax,   -96(%rbp)               /* rows */
        movq    \ncol,  %rax
        movq    %rax,   -104(%rbp)              /* cols */
        movq    \kdim,  %rax
        movq    %rax,   -112(%rbp)              /* K    */
        leaq    (,%rax,8), %r15                 /* sL = 8*K      */
        movq    -104(%rbp), %rbx
        shlq    $3,     %rbx                    /* sR = sO = 8*cols */

        movq    -96(%rbp),  %rax
        andq    $-4,    %rax
        movq    %rax,   -136(%rbp)              /* rows4 = rows & ~3 */
        movq    -104(%rbp), %rax
        andq    $-8,    %rax
        movq    %rax,   -144(%rbp)              /* cols8 = cols & ~7 */
        movq    -104(%rbp), %rax
        andq    $-4,    %rax
        movq    %rax,   -152(%rbp)              /* cols4 = cols & ~3 */

        /* -------- loop A : 4 rows x 8 columns -------------------- */
        movq    -136(%rbp), %rax                /* need at least 4 rows */
        testq   %rax,   %rax
        je      .L\@_aend
        movq    -144(%rbp), %rax                /* and at least 8 cols */
        testq   %rax,   %rax
        je      .L\@_aend
        movq    $0,     -120(%rbp)              /* i0 = 0 */
.L\@_ai:
        movq    $0,     -128(%rbp)              /* j0 = 0 */
.L\@_aj:
        movq    -120(%rbp), %rax
        imulq   %r15,   %rax
        addq    %r12,   %rax                    /* p0 = L + i0*sL      */
        leaq    (%rax,%r15,2), %rcx             /* p2 = p0 + 2*sL      */
        movq    -128(%rbp), %r11
        leaq    (%r13,%r11,8), %rdi             /* q = R + j0*8        */
        movq    -120(%rbp), %r9
        imulq   %rbx,   %r9
        addq    %r14,   %r9
        leaq    (%r9,%r11,8), %r9               /* dest = O+i0*sO+j0*8 */
        leaq    (%rbx,%rbx,2), %r10             /* r10 = 3*sO          */
        movq    -112(%rbp), %r8                 /* K */

        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7
.L\@_ak:
        vmovupd      (%rdi),      %ymm8
        vmovupd      32(%rdi),    %ymm9
        vbroadcastsd (%rax),      %ymm10
        vbroadcastsd (%rax,%r15), %ymm11
        vbroadcastsd (%rcx),      %ymm12
        vbroadcastsd (%rcx,%r15), %ymm13
        vmulpd  %ymm10, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm0,  %ymm0
        vmulpd  %ymm11, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm1,  %ymm1
        vmulpd  %ymm12, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm2,  %ymm2
        vmulpd  %ymm13, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm3,  %ymm3
        vmulpd  %ymm10, %ymm9,  %ymm14
        vaddpd  %ymm14, %ymm4,  %ymm4
        vmulpd  %ymm11, %ymm9,  %ymm14
        vaddpd  %ymm14, %ymm5,  %ymm5
        vmulpd  %ymm12, %ymm9,  %ymm14
        vaddpd  %ymm14, %ymm6,  %ymm6
        vmulpd  %ymm13, %ymm9,  %ymm14
        vaddpd  %ymm14, %ymm7,  %ymm7
        addq    $8,     %rax
        addq    $8,     %rcx
        addq    %rbx,   %rdi
        decq    %r8
        jnz     .L\@_ak

        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, (%r9,%rbx)
        vmovupd %ymm2, (%r9,%rbx,2)
        vmovupd %ymm3, (%r9,%r10)
        leaq    32(%r9), %r11
        vmovupd %ymm4, (%r11)
        vmovupd %ymm5, (%r11,%rbx)
        vmovupd %ymm6, (%r11,%rbx,2)
        vmovupd %ymm7, (%r11,%r10)

        addq    $8,     -128(%rbp)
        movq    -128(%rbp), %rax
        cmpq    -144(%rbp), %rax
        jb      .L\@_aj
        addq    $4,     -120(%rbp)
        movq    -120(%rbp), %rax
        cmpq    -136(%rbp), %rax
        jb      .L\@_ai
.L\@_aend:

        /* -------- loop B : 4 rows x 4 columns (column band) ------- */
        movq    -136(%rbp), %rax                /* need at least 4 rows */
        testq   %rax,   %rax
        je      .L\@_bend
        movq    -144(%rbp), %rax
        cmpq    -152(%rbp), %rax
        jnb     .L\@_bend                       /* nothing between cols8 and cols4 */
        movq    $0,     -120(%rbp)
.L\@_bi:
        movq    -120(%rbp), %rax
        imulq   %r15,   %rax
        addq    %r12,   %rax                    /* p0 = L + i0*sL */
        leaq    (%rax,%r15,2), %rcx             /* p2 */
        movq    -144(%rbp), %r11                /* j0 = cols8 */
        leaq    (%r13,%r11,8), %rdi             /* R + j0*8 */
        movq    -120(%rbp), %r9
        imulq   %rbx,   %r9
        addq    %r14,   %r9
        leaq    (%r9,%r11,8), %r9               /* O + i0*sO + j0*8 */
        leaq    (%rbx,%rbx,2), %r10             /* 3*sO */
        movq    -112(%rbp), %r8

        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
.L\@_bk:
        vmovupd      (%rdi),      %ymm8
        vbroadcastsd (%rax),      %ymm10
        vbroadcastsd (%rax,%r15), %ymm11
        vbroadcastsd (%rcx),      %ymm12
        vbroadcastsd (%rcx,%r15), %ymm13
        vmulpd  %ymm10, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm0,  %ymm0
        vmulpd  %ymm11, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm1,  %ymm1
        vmulpd  %ymm12, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm2,  %ymm2
        vmulpd  %ymm13, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm3,  %ymm3
        addq    $8,     %rax
        addq    $8,     %rcx
        addq    %rbx,   %rdi
        decq    %r8
        jnz     .L\@_bk

        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, (%r9,%rbx)
        vmovupd %ymm2, (%r9,%rbx,2)
        vmovupd %ymm3, (%r9,%r10)

        addq    $4,     -120(%rbp)
        movq    -120(%rbp), %rax
        cmpq    -136(%rbp), %rax
        jb      .L\@_bi
.L\@_bend:

        /* -------- loop C : 1 row x 4 columns (row tail) ----------- */
        movq    -136(%rbp), %rax
        movq    %rax,   -120(%rbp)              /* i = rows4 */
.L\@_ci:
        movq    -120(%rbp), %rax
        cmpq    -96(%rbp),  %rax
        jnb     .L\@_cend
        movq    -152(%rbp), %rax
        testq   %rax,   %rax
        je      .L\@_cnext
        movq    $0,     -128(%rbp)              /* j0 = 0 */
.L\@_cj:
        movq    -120(%rbp), %rax
        imulq   %r15,   %rax
        addq    %r12,   %rax                    /* L + i*sL */
        movq    -128(%rbp), %r11
        leaq    (%r13,%r11,8), %rdi             /* R + j0*8 */
        movq    -120(%rbp), %r9
        imulq   %rbx,   %r9
        addq    %r14,   %r9
        leaq    (%r9,%r11,8), %r9               /* O + i*sO + j0*8 */
        movq    -112(%rbp), %r8

        vxorpd  %ymm0,  %ymm0,  %ymm0
.L\@_ck:
        vmovupd      (%rdi), %ymm8
        vbroadcastsd (%rax), %ymm10
        vmulpd  %ymm10, %ymm8,  %ymm14
        vaddpd  %ymm14, %ymm0,  %ymm0
        addq    $8,     %rax
        addq    %rbx,   %rdi
        decq    %r8
        jnz     .L\@_ck

        vmovupd %ymm0, (%r9)

        addq    $4,     -128(%rbp)
        movq    -128(%rbp), %rax
        cmpq    -152(%rbp), %rax
        jb      .L\@_cj
.L\@_cnext:
        addq    $1,     -120(%rbp)
        jmp     .L\@_ci
.L\@_cend:

        /* -------- loop D : scalar tail columns -------------------- */
        movq    -152(%rbp), %rax
        movq    %rax,   -128(%rbp)              /* c = cols4 */
.L\@_dc:
        movq    -128(%rbp), %rax
        cmpq    -104(%rbp), %rax
        jnb     .L\@_dend
        movq    $0,     -120(%rbp)              /* i = 0 */
.L\@_di:
        movq    -120(%rbp), %rax
        imulq   %r15,   %rax
        addq    %r12,   %rax                    /* p = L + i*sL */
        movq    -128(%rbp), %rdx
        leaq    (%r13,%rdx,8), %rdx             /* q = R + c*8 */
        movq    -112(%rbp), %r8
        vxorpd  %xmm0,  %xmm0,  %xmm0
.L\@_dk:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rdx), %xmm1,  %xmm1
        vaddsd  %xmm1, %xmm0,  %xmm0
        addq    $8,     %rax
        addq    %rbx,   %rdx
        decq    %r8
        jnz     .L\@_dk

        movq    -120(%rbp), %rcx
        imulq   %rbx,   %rcx
        addq    %r14,   %rcx
        movq    -128(%rbp), %rdx
        vmovsd  %xmm0, (%rcx,%rdx,8)            /* O[i][c] */

        addq    $1,     -120(%rbp)
        movq    -120(%rbp), %rax
        cmpq    -96(%rbp),  %rax
        jb      .L\@_di
        addq    $1,     -128(%rbp)
        jmp     .L\@_dc
.L\@_dend:
        .endm


mm3:
        pushq   %rbp
        movq    %rsp,   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $184,   %rsp                    /* keeps %rsp 16-byte aligned */

        /* register arguments */
        movq    %rdi,   -48(%rbp)               /* ni */
        movq    %rsi,   -56(%rbp)               /* nj */
        movq    %rdx,   -64(%rbp)               /* nk */
        movq    %rcx,   -72(%rbp)               /* nl */
        movq    %r8,    -80(%rbp)               /* nm */
        movq    %r9,    -88(%rbp)               /* E  */
        /* stack arguments: 16=A 24=B 32=F 40=C 48=D 56=G (off %rbp) */

        /* --- stage 1 : E = A * B  (ni x nk)*(nk x nj) ------------- */
        MMSTAGE 16(%rbp), 24(%rbp), -88(%rbp), -48(%rbp), -56(%rbp), -64(%rbp)

        /* --- stage 2 : F = C * D  (nj x nm)*(nm x nl) ------------- */
        MMSTAGE 40(%rbp), 48(%rbp), 32(%rbp), -56(%rbp), -72(%rbp), -80(%rbp)

        /* --- stage 3 : G = E * F  (ni x nj)*(nj x nl) ------------- */
        MMSTAGE -88(%rbp), 32(%rbp), 56(%rbp), -48(%rbp), -72(%rbp), -56(%rbp)

        /* --- epilogue -------------------------------------------- */
        addq    $184,   %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
