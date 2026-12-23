/* mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 *   E = A * B   (ni x nk) * (nk x nj)     -- intermediate
 *   F = C * D   (nj x nm) * (nm x nl)     -- intermediate
 *   G = E * F   (ni x nj) * (nj x nl)     -- output
 *
 * All matrices are row-major.  E and F are scratch space.
 * x86-64 System V, AT&T syntax, GNU assembler, AVX/AVX2, no function calls.
 *
 * Register roles while one stage runs:
 *   r12 = base of the left  operand L
 *   r13 = base of the right operand R
 *   r14 = base of the output      O
 *   r15 = sL = K*8        (row stride of L,  bytes)
 *   rbx = sR = sO = cols*8 (row stride of R and of O, bytes)
 *
 * Stack frame slots (all accessed off %rbp):
 *   -48 ni   -56 nj   -64 nk   -72 nl   -80 nm   -88 E
 *   -96 rows(per stage)  -104 cols(per stage)  -112 K(per stage)
 *   -120 row counter     -128 column counter
 *   -136 rowsFull4       -144 colFull8        -152 colFull4
 */

        /* -----------------------------------------------------------------
         * STAGE : one full matrix product  O = L * R
         *   \NRows rows (n), \NCols columns (m), \NK reduction length (K)
         *   \Lp, \Rp, \Op are memory operands holding the three base pointers
         * ----------------------------------------------------------------- */
        .macro  STAGE  Lp, Rp, Op, NRows, NCols, NK

        movq    \Lp, %r12
        movq    \Rp, %r13
        movq    \Op, %r14
        movq    \NRows, %rax
        movq    %rax, -96(%rbp)                 /* rows */
        movq    \NCols, %rax
        movq    %rax, -104(%rbp)                /* cols */
        movq    \NK, %rax
        movq    %rax, -112(%rbp)                /* K    */
        movq    %rax, %r15
        shlq    $3, %r15                        /* sL = K*8    */
        movq    -104(%rbp), %rbx
        shlq    $3, %rbx                        /* sR = sO = cols*8 */

        /* bounds */
        movq    -96(%rbp), %rax
        andq    $-4, %rax
        movq    %rax, -136(%rbp)                /* rowsFull4 */
        movq    -104(%rbp), %rax
        andq    $-8, %rax
        movq    %rax, -144(%rbp)                /* colFull8  */
        movq    -104(%rbp), %rax
        andq    $-4, %rax
        movq    %rax, -152(%rbp)                /* colFull4  */

        /* =============== Loop A : 4 rows x 8 columns =============== */
        cmpq    $0, -144(%rbp)
        je      .L\@_Aend
        cmpq    $0, -136(%rbp)
        je      .L\@_Aend
        movq    $0, -120(%rbp)                  /* i0 = 0 */
.L\@_Ai:
        movq    $0, -128(%rbp)                  /* j0 = 0 */
.L\@_Aj:
        /* p0..p3 = L + (i0+0..3)*sL */
        movq    -120(%rbp), %rax
        imulq   %r15, %rax
        addq    %r12, %rax
        leaq    (%rax,%r15), %rcx
        leaq    (%rcx,%r15), %rdx
        leaq    (%rdx,%r15), %rsi
        /* R cursor = R + j0*8 */
        movq    -128(%rbp), %rdi
        leaq    (%r13,%rdi,8), %rdi
        /* out pointer = O + i0*sO + j0*8 */
        movq    -120(%rbp), %r9
        imulq   %rbx, %r9
        addq    %r14, %r9
        movq    -128(%rbp), %r11
        leaq    (%r9,%r11,8), %r9
        leaq    (%rbx,%rbx,2), %r10             /* 3*sO */
        movq    -112(%rbp), %r8                 /* K */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
.L\@_Ak:
        vmovupd      (%rdi), %ymm8
        vmovupd      32(%rdi), %ymm9
        vbroadcastsd (%rax), %ymm10
        vbroadcastsd (%rcx), %ymm11
        vbroadcastsd (%rdx), %ymm12
        vbroadcastsd (%rsi), %ymm13
        vmulpd  %ymm10, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm11, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm12, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm3, %ymm3
        vmulpd  %ymm10, %ymm9, %ymm14
        vaddpd  %ymm14, %ymm4, %ymm4
        vmulpd  %ymm11, %ymm9, %ymm14
        vaddpd  %ymm14, %ymm5, %ymm5
        vmulpd  %ymm12, %ymm9, %ymm14
        vaddpd  %ymm14, %ymm6, %ymm6
        vmulpd  %ymm13, %ymm9, %ymm14
        vaddpd  %ymm14, %ymm7, %ymm7
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        addq    %rbx, %rdi
        decq    %r8
        jnz     .L\@_Ak

        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, (%r9,%rbx)
        vmovupd %ymm2, (%r9,%rbx,2)
        vmovupd %ymm3, (%r9,%r10)
        leaq    32(%r9), %r11
        vmovupd %ymm4, (%r11)
        vmovupd %ymm5, (%r11,%rbx)
        vmovupd %ymm6, (%r11,%rbx,2)
        vmovupd %ymm7, (%r11,%r10)

        addq    $8, -128(%rbp)
        movq    -128(%rbp), %rax
        cmpq    -144(%rbp), %rax
        jb      .L\@_Aj
        addq    $4, -120(%rbp)
        movq    -120(%rbp), %rax
        cmpq    -136(%rbp), %rax
        jb      .L\@_Ai
.L\@_Aend:

        /* =============== Loop B : 4 rows x 4 columns ===============
         * middle column band [colFull8, colFull8+4), only when cols%8 >= 4 */
        movq    -144(%rbp), %rax
        cmpq    -152(%rbp), %rax
        jnb     .L\@_Bend
        cmpq    $0, -136(%rbp)
        je      .L\@_Bend
        movq    $0, -120(%rbp)                  /* i0 = 0 */
.L\@_Bi:
        movq    -144(%rbp), %rax
        movq    %rax, -128(%rbp)                /* j0 = colFull8 */
        /* p0..p3 */
        movq    -120(%rbp), %rax
        imulq   %r15, %rax
        addq    %r12, %rax
        leaq    (%rax,%r15), %rcx
        leaq    (%rcx,%r15), %rdx
        leaq    (%rdx,%r15), %rsi
        movq    -128(%rbp), %rdi
        leaq    (%r13,%rdi,8), %rdi
        movq    -120(%rbp), %r9
        imulq   %rbx, %r9
        addq    %r14, %r9
        movq    -128(%rbp), %r11
        leaq    (%r9,%r11,8), %r9
        leaq    (%rbx,%rbx,2), %r10
        movq    -112(%rbp), %r8

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
.L\@_Bk:
        vmovupd      (%rdi), %ymm8
        vbroadcastsd (%rax), %ymm10
        vbroadcastsd (%rcx), %ymm11
        vbroadcastsd (%rdx), %ymm12
        vbroadcastsd (%rsi), %ymm13
        vmulpd  %ymm10, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm11, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm12, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm3, %ymm3
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        addq    %rbx, %rdi
        decq    %r8
        jnz     .L\@_Bk

        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, (%r9,%rbx)
        vmovupd %ymm2, (%r9,%rbx,2)
        vmovupd %ymm3, (%r9,%r10)

        addq    $4, -120(%rbp)
        movq    -120(%rbp), %rax
        cmpq    -136(%rbp), %rax
        jb      .L\@_Bi
.L\@_Bend:

        /* =============== Loop C : 1 row x 4 columns ===============
         * remaining rows [rowsFull4, rows) and columns [0, colFull4) */
        cmpq    $0, -152(%rbp)
        je      .L\@_Cend
        movq    -136(%rbp), %rax
        movq    %rax, -120(%rbp)                /* i = rowsFull4 */
        cmpq    -96(%rbp), %rax
        jnb     .L\@_Cend
.L\@_Ci:
        movq    $0, -128(%rbp)                  /* j0 = 0 */
.L\@_Cj:
        movq    -120(%rbp), %rax
        imulq   %r15, %rax
        addq    %r12, %rax                      /* L + i*sL */
        movq    -128(%rbp), %rdi
        leaq    (%r13,%rdi,8), %rdi             /* R + j0*8 */
        movq    -120(%rbp), %r9
        imulq   %rbx, %r9
        addq    %r14, %r9
        movq    -128(%rbp), %r11
        leaq    (%r9,%r11,8), %r9               /* O + i*sO + j0*8 */
        movq    -112(%rbp), %r8

        vxorpd  %ymm0, %ymm0, %ymm0
.L\@_Ck:
        vmovupd      (%rdi), %ymm8
        vbroadcastsd (%rax), %ymm10
        vmulpd  %ymm10, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm0, %ymm0
        addq    $8, %rax
        addq    %rbx, %rdi
        decq    %r8
        jnz     .L\@_Ck

        vmovupd %ymm0, (%r9)

        addq    $4, -128(%rbp)
        movq    -128(%rbp), %rax
        cmpq    -152(%rbp), %rax
        jb      .L\@_Cj
        addq    $1, -120(%rbp)
        movq    -120(%rbp), %rax
        cmpq    -96(%rbp), %rax
        jb      .L\@_Ci
.L\@_Cend:

        /* =============== Loop D : scalar tail columns ===============
         * columns [colFull4, cols), all rows */
        movq    -152(%rbp), %rax
        movq    %rax, -128(%rbp)                /* c = colFull4 */
.L\@_Dc:
        movq    -128(%rbp), %rax
        cmpq    -104(%rbp), %rax
        jnb     .L\@_Dend
        movq    $0, -120(%rbp)                  /* i = 0 */
.L\@_Di:
        movq    -120(%rbp), %rax
        imulq   %r15, %rax
        addq    %r12, %rax                      /* p = L + i*sL          */
        movq    -128(%rbp), %rdx
        leaq    (%r13,%rdx,8), %rdx             /* q = R + c*8 + k*sR    */
        movq    -112(%rbp), %r8
        vxorpd  %xmm0, %xmm0, %xmm0
.L\@_Dk:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %rbx, %rdx
        decq    %r8
        jnz     .L\@_Dk
        movq    -120(%rbp), %rcx
        imulq   %rbx, %rcx
        addq    %r14, %rcx
        movq    -128(%rbp), %rdx
        vmovsd  %xmm0, (%rcx,%rdx,8)            /* O[i][c] */

        addq    $1, -120(%rbp)
        movq    -120(%rbp), %rax
        cmpq    -96(%rbp), %rax
        jb      .L\@_Di
        addq    $1, -128(%rbp)
        jmp     .L\@_Dc
.L\@_Dend:
        .endm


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
        subq    $184, %rsp                      /* keeps %rsp 16-byte aligned */

        /* register arguments */
        movq    %rdi, -48(%rbp)                 /* ni */
        movq    %rsi, -56(%rbp)                 /* nj */
        movq    %rdx, -64(%rbp)                 /* nk */
        movq    %rcx, -72(%rbp)                 /* nl */
        movq    %r8,  -80(%rbp)                 /* nm */
        movq    %r9,  -88(%rbp)                 /* E  */

        /* stack arguments: 16(%rbp)=A, 24=B, 32=F, 40=C, 48=D, 56=G */

        /* --- stage 1 : E = A * B  (ni x nk) * (nk x nj) -------------- */
        STAGE   "16(%rbp)", "24(%rbp)", "-88(%rbp)",
                "-48(%rbp)", "-56(%rbp)", "-64(%rbp)"

        /* --- stage 2 : F = C * D  (nj x nm) * (nm x nl) -------------- */
        STAGE   "40(%rbp)", "48(%rbp)", "32(%rbp)",
                "-56(%rbp)", "-72(%rbp)", "-80(%rbp)"

        /* --- stage 3 : G = E * F  (ni x nj) * (nj x nl) -------------- */
        STAGE   "-88(%rbp)", "32(%rbp)", "56(%rbp)",
                "-48(%rbp)", "-72(%rbp)", "-56(%rbp)"

        /* --- epilogue -------------------------------------------- */
        addq    $184, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
