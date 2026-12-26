/* ------------------------------------------------------------------
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D, double *G)
 *
 *   E = A * B        (ni x nk) * (nk x nj) -> (ni x nj)
 *   F = C * D        (nj x nm) * (nm x nl) -> (nj x nl)
 *   G = E * F        (ni x nj) * (nj x nl) -> (ni x nl)
 *
 * All matrices are row major.  Everything is done with AVX (256 bit)
 * vector arithmetic, four doubles wide, accumulating a block of output
 * columns in ymm registers while walking the k dimension (the order of the
 * additions is identical to the C code, and no FMA is used).  Stubs of
 * 1..3 remaining columns are computed with scalar SSE2 arithmetic; no
 * memory outside of the matrices is ever touched.
 *
 * System V AMD64 ABI:  ni=%rdi  nj=%rsi  nk=%rdx  nl=%rcx  nm=%r8  E=%r9
 *   and on the stack (rbp relative):  A=16(%rbp)  B=24(%rbp)  F=32(%rbp)
 *                                     C=40(%rbp)  D=48(%rbp)  G=56(%rbp)
 * ------------------------------------------------------------------ */

        .text
        .p2align    4
        .globl      mm3
        .type       mm3, @function

/* -------------------------------------------------------------------
 * MM_MUL lbl
 *   r12 = number of output rows  (destroyed)
 *   r13 = number of output columns (= columns of the right matrix)
 *   r14 = inner dimension K
 *   rbx = left matrix base (M x K), advanced by K*8 after every row
 *   r15 = right matrix base (K x N), kept
 *   rdi = output base (M x N), advanced by N*8 after every row
 *   clobbers: rax, rcx, rdx, rsi, r8-r11 and ymm0-ymm6
 * ------------------------------------------------------------------- */
        .macro  MM_MUL  lbl

        leaq    0(,%r13,8), %r10        /* row stride of right / out      */
        leaq    0(,%r14,8), %r11        /* row stride of left             */

.Lrow_\lbl:
        movq    %r15, %r8               /* &right[0][j]                   */
        movq    %rdi, %r9               /* &out[i][j]                     */
        movq    %r13, %rsi              /* columns still to do            */

        /* ---- 16 columns at a time, 4 accumulators ---- */
.Lblk16_\lbl:
        cmpq    $16, %rsi
        jb      .Lblk4_\lbl
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovapd %ymm0, %ymm1
        vmovapd %ymm0, %ymm2
        vmovapd %ymm0, %ymm3
        movq    %rbx, %rax              /* &left[i][0]                    */
        movq    %r8,  %rcx              /* &right[k][j]                   */
        movq    %r14, %rdx              /* k counter                      */
.Lk16_\lbl:
        vbroadcastsd (%rax), %ymm4      /* left[i][k]                     */
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $8, %rax                /* next element of the left row   */
        addq    %r10, %rcx              /* next row of the right matrix   */
        decq    %rdx
        jnz     .Lk16_\lbl
        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, 32(%r9)
        vmovupd %ymm2, 64(%r9)
        vmovupd %ymm3, 96(%r9)
        addq    $128, %r8
        addq    $128, %r9
        subq    $16, %rsi
        jmp     .Lblk16_\lbl

        /* ---- 4 columns at a time ---- */
.Lblk4_\lbl:
        cmpq    $4, %rsi
        jb      .Ltail_\lbl
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rbx, %rax
        movq    %r8,  %rcx
        movq    %r14, %rdx
.Lk4_\lbl:
        vbroadcastsd (%rax), %ymm4
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rax
        addq    %r10, %rcx
        decq    %rdx
        jnz     .Lk4_\lbl
        vmovupd %ymm0, (%r9)
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rsi
        jmp     .Lblk4_\lbl

        /* ---- the last 1..3 columns, one at a time ---- */
.Ltail_\lbl:
        testq   %rsi, %rsi
        jz      .Lnext_\lbl
.Lcol_\lbl:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rbx, %rax
        movq    %r8,  %rcx
        movq    %r14, %rdx
.Lkt_\lbl:
        vmovsd  (%rax), %xmm2           /* left[i][k]                     */
        vmovsd  (%rcx), %xmm3           /* right[k][j]                    */
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r10, %rcx
        decq    %rdx
        jnz     .Lkt_\lbl
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rsi
        jnz     .Lcol_\lbl

.Lnext_\lbl:
        addq    %r11, %rbx              /* next row of the left matrix    */
        addq    %r10, %rdi              /* next row of the output         */
        decq    %r12
        jnz     .Lrow_\lbl
        .endm

mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        movq    %rdi, -48(%rbp)         /* ni */
        movq    %rsi, -56(%rbp)         /* nj */
        movq    %rdx, -64(%rbp)         /* nk */
        movq    %rcx, -72(%rbp)         /* nl */
        movq    %r8,  -80(%rbp)         /* nm */
        movq    %r9,  -88(%rbp)         /* E  */

        /* ------------------ E = A * B ------------------ */
        movq    -48(%rbp), %r12         /* rows = ni */
        movq    -56(%rbp), %r13         /* cols = nj */
        movq    -64(%rbp), %r14         /* K    = nk */
        movq    16(%rbp),  %rbx         /* A */
        movq    24(%rbp),  %r15         /* B */
        movq    -88(%rbp), %rdi         /* E */
        MM_MUL  mm1

        /* ------------------ F = C * D ------------------ */
        movq    -56(%rbp), %r12         /* rows = nj */
        movq    -72(%rbp), %r13         /* cols = nl */
        movq    -80(%rbp), %r14         /* K    = nm */
        movq    40(%rbp),  %rbx         /* C */
        movq    48(%rbp),  %r15         /* D */
        movq    32(%rbp),  %rdi         /* F */
        MM_MUL  mm2

        /* ------------------ G = E * F ------------------ */
        movq    -48(%rbp), %r12         /* rows = ni */
        movq    -72(%rbp), %r13         /* cols = nl */
        movq    -56(%rbp), %r14         /* K    = nj */
        movq    -88(%rbp), %rbx         /* E */
        movq    32(%rbp),  %r15         /* F */
        movq    56(%rbp),  %rdi         /* G */
        MM_MUL  mm3

        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section    .note.GNU-stack,"",@progbits
