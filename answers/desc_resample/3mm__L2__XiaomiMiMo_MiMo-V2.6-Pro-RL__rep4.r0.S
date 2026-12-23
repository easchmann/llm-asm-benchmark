/* ---------------------------------------------------------------------------
 * mm3:
 *      G = (A*B) * (C*D)
 *
 *   A : ni x nk     B : nk x nj     E : ni x nj   (scratch, holds A*B)
 *   C : nj x nm     D : nm x nl     F : nj x nl   (scratch, holds C*D)
 *   G : ni x nl     = (A*B) * (C*D)
 *
 *  All matrices are stored row-major (element (i,j) of a matrix with c
 *  columns lives at index i*c + j).  Every size is >= 1.
 *
 *  x86-64, System V AMD64 ABI, GNU assembler (AT&T), SSE2/AVX (no AVX-512),
 *  leaf function (no calls).
 * ---------------------------------------------------------------------------
 */

/* ---------------------------------------------------------------------------
 * MATMUL dloc, aloc, bloc, mloc, kloc, nloc
 *
 *   Dst = A * B
 *     A   : M x K   row-major (K columns)      base pointer in *aloc
 *     B   : K x N   row-major (N columns)      base pointer in *bloc
 *     Dst : M x N   row-major (N columns)      base pointer in *dloc
 *
 *  The last three arguments are memory locations holding the loop bounds
 *  M (#rows of A/Dst), K (shared dimension) and N (#columns of B/Dst).
 *  Dst is completely overwritten.
 *
 *  The inner loop is a rank-1 update of a row of Dst:
 *      Dst[i][j] += A[i][k] * B[k][j]      for j = 0 .. N-1
 *  and is vectorised with 256-bit packed doubles (4-wide), unrolled by 4
 *  (16 doubles / iteration) with a 4-wide tail and a scalar tail.
 *
 *  Clobbers: rax, rcx, rdx, rsi, rdi, r8-r15, ymm0-ymm4
 * ------------------------------------------------------------------------- */
.macro MATMUL dloc, aloc, bloc, mloc, kloc, nloc
    movq    \dloc, %rdi          /* Dst base                       */
    movq    \aloc, %r8           /* A base                         */
    movq    \bloc, %r9           /* B base                         */
    movq    \mloc, %r12          /* M : #rows A / Dst              */
    movq    \kloc, %r13          /* K : #cols A / #rows B          */
    movq    \nloc, %rsi          /* N : #cols B / Dst              */

    testq   %r12, %r12
    jz      .Lmm\@_done

.Lmm\@_row:
    /* ---------- clear the destination row (N doubles at %rdi) ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %rax
    movq    %rsi, %r11
    shrq    $2, %r11
    jz      .Lmm\@_z2
.Lmm\@_z1:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r11
    jnz     .Lmm\@_z1
.Lmm\@_z2:
    movq    %rsi, %r11
    andq    $3, %r11
    jz      .Lmm\@_kinit
.Lmm\@_z3:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .Lmm\@_z3

    /* ------------------- loop over the shared dimension ---------------- */
.Lmm\@_kinit:
    movq    %r13, %rdx           /* K loop counter                 */
    movq    %r8, %r14            /* walking pointer into A         */
    movq    %r9, %r15            /* walking pointer into B         */

.Lmm\@_kloop:
    testq   %rdx, %rdx
    jz      .Lmm\@_kend

    vbroadcastsd (%r14), %ymm4   /* ymm4 = A[i][k] (all lanes)     */

    movq    %rdi, %rax           /* walking pointer into the row   */
    movq    %r15, %r10           /* walking pointer into B[k][*]   */
    movq    %rsi, %rcx           /* leftover after the 16-wide part*/
    andq    $15, %rcx
    movq    %rsi, %r11
    shrq    $4, %r11             /* # of 16-double groups          */
    jz      .Lmm\@_c4

    /* -------------------- 16 doubles per iteration -------------------- */
.Lmm\@_g16:
    vmovupd  0(%r10), %ymm0
    vmovupd 32(%r10), %ymm1
    vmulpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd   0(%rax), %ymm0, %ymm0
    vaddpd  32(%rax), %ymm1, %ymm1
    vmovupd %ymm0,  0(%rax)
    vmovupd %ymm1, 32(%rax)

    vmovupd 64(%r10), %ymm2
    vmovupd 96(%r10), %ymm3
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  64(%rax), %ymm2, %ymm2
    vaddpd  96(%rax), %ymm3, %ymm3
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)

    addq    $128, %rax
    addq    $128, %r10
    decq    %r11
    jnz     .Lmm\@_g16

    /* ---------------------- 4 doubles per iteration ------------------- */
.Lmm\@_c4:
    movq    %rcx, %r11
    shrq    $2, %r11
    jz      .Lmm\@_sc
.Lmm\@_c4l:
    vmovupd (%r10), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $32, %r10
    decq    %r11
    jnz     .Lmm\@_c4l

    /* --------------------------- scalar tail -------------------------- */
.Lmm\@_sc:
    andq    $3, %rcx
    jz      .Lmm\@_knxt
.Lmm\@_scl:
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %r10
    decq    %rcx
    jnz     .Lmm\@_scl

.Lmm\@_knxt:
    addq    $8, %r14             /* next element of the A row      */
    leaq    (%r15,%rsi,8), %r15  /* next row of B                  */
    decq    %rdx
    jnz     .Lmm\@_kloop

.Lmm\@_kend:
    leaq    (%rdi,%rsi,8), %rdi  /* next row of Dst                */
    leaq    (%r8,%r13,8), %r8    /* next row of A                  */
    decq    %r12
    jnz     .Lmm\@_row

.Lmm\@_done:
.endm
/* ------------------------------------------------------------------------- */

    .text
    .p2align 4,,15
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    /* System V AMD64 arguments:
     *   %rdi=ni  %rsi=nj  %rdx=nk  %rcx=nl  %r8=nm  %r9=E
     *   16(%rbp)=A  24(%rbp)=B  32(%rbp)=F  40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
     */
    movq    %rdi, -40(%rbp)          /* ni */
    movq    %rsi, -48(%rbp)          /* nj */
    movq    %rdx, -56(%rbp)          /* nk */
    movq    %rcx, -64(%rbp)          /* nl */
    movq    %r8,  -72(%rbp)          /* nm */
    movq    %r9,  -80(%rbp)          /* E  */
    movq    16(%rbp), %rax
    movq    %rax, -88(%rbp)          /* A  */
    movq    24(%rbp), %rax
    movq    %rax, -96(%rbp)          /* B  */
    movq    32(%rbp), %rax
    movq    %rax, -104(%rbp)         /* F  */
    movq    40(%rbp), %rax
    movq    %rax, -112(%rbp)         /* C  */
    movq    48(%rbp), %rax
    movq    %rax, -120(%rbp)         /* D  */
    movq    56(%rbp), %rax
    movq    %rax, -128(%rbp)         /* G  */

    /* ------------------ E (ni x nj) = A (ni x nk) * B (nk x nj) -------- */
    MATMUL -80(%rbp), -88(%rbp), -96(%rbp), -40(%rbp), -56(%rbp), -48(%rbp)

    /* ------------------ F (nj x nl) = C (nj x nm) * D (nm x nl) -------- */
    MATMUL -104(%rbp), -112(%rbp), -120(%rbp), -48(%rbp), -72(%rbp), -64(%rbp)

    /* ------------------ G (ni x nl) = E (ni x nj) * F (nj x nl) -------- */
    MATMUL -128(%rbp), -80(%rbp), -104(%rbp), -40(%rbp), -48(%rbp), -64(%rbp)

    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size   mm3, .-mm3
