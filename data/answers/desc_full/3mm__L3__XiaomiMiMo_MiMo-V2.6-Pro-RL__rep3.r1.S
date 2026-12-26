/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 *  E = A * B : (ni x nk) * (nk x nj) -> ni x nj
 *  F = C * D : (nj x nm) * (nm x nl) -> nj x nl
 *  G = E * F : (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices are row-major.  E and F are scratch (their final
 * contents are not inspected), G is written only.
 *
 * Every product is formed with a single generic kernel
 *
 *      O(p x rc) = L(p x q) * R(q x rc)
 *
 * looped as  for i: for k: a = L[i][k]; O[i][:] += a * R[k][:]
 *
 * i.e. a rank-1 ("axpy"-style) update, which vectorises nicely over
 * the column index.  Each output row is zeroed before it is used.
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*----------------------------------------------------------------------
 * Macro: O = L*R
 *
 *   r12 = p    rows of L and O
 *   r13 = q    common dimension
 *   r14 = rc   columns of R and O
 *   r15 = L
 *   rbx = R
 *   rbp = O
 *
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm0..ymm4
 *--------------------------------------------------------------------*/
.macro MMUL
    leaq    (,%r14,8), %r9          /* r9  = rc*8  (row stride)        */
    movq    %rbp, %r10              /* r10 = &O[i][0]                  */
    movq    %r15, %r11              /* r11 = &L[i][0]                  */
    movq    %r12, %rax              /* rows remaining                  */

.Lrow\@:
    /* ---------------- zero the row O[i][:] ---------------- */
    /* (ymm0 must be re-zeroed here: the k-loop clobbers it)  */
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r10, %rdi
    movq    %r14, %rcx
    cmpq    $16, %rcx
    jb      .Lz4\@
.Lz16\@:
    vmovupd %ymm0,   0(%rdi)
    vmovupd %ymm0,  32(%rdi)
    vmovupd %ymm0,  64(%rdi)
    vmovupd %ymm0,  96(%rdi)
    addq    $128, %rdi
    subq    $16, %rcx
    cmpq    $16, %rcx
    jae     .Lz16\@
.Lz4\@:
    cmpq    $4, %rcx
    jb      .Lz1\@
.Lz4loop\@:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lz4loop\@
.Lz1\@:
    testq   %rcx, %rcx
    jz      .Lzdone\@
.Lz1loop\@:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lz1loop\@
.Lzdone\@:

    /* ---------------- k loop ---------------- */
    movq    %rbx, %rdx              /* rdx = &R[k][0]                  */
    movq    %r13, %r8               /* k iterations left               */
.Lk\@:
    vbroadcastsd (%r11), %ymm2      /* a = L[i][k]                     */

    movq    %rdx, %rsi
    movq    %r10, %rdi
    movq    %r14, %rcx

    cmpq    $16, %rcx
    jb      .La4\@
.La16\@:
    vmovupd   0(%rsi), %ymm0
    vmovupd  32(%rsi), %ymm1
    vmovupd  64(%rsi), %ymm3
    vmovupd  96(%rsi), %ymm4
    vmulpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm2, %ymm1, %ymm1
    vmulpd   %ymm2, %ymm3, %ymm3
    vmulpd   %ymm2, %ymm4, %ymm4
    vaddpd    0(%rdi), %ymm0, %ymm0
    vaddpd   32(%rdi), %ymm1, %ymm1
    vaddpd   64(%rdi), %ymm3, %ymm3
    vaddpd   96(%rdi), %ymm4, %ymm4
    vmovupd  %ymm0,   0(%rdi)
    vmovupd  %ymm1,  32(%rdi)
    vmovupd  %ymm3,  64(%rdi)
    vmovupd  %ymm4,  96(%rdi)
    addq    $128, %rsi
    addq    $128, %rdi
    subq    $16, %rcx
    cmpq    $16, %rcx
    jae     .La16\@

.La4\@:
    cmpq    $4, %rcx
    jb      .La1\@
.La4loop\@:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .La4loop\@

.La1\@:
    testq   %rcx, %rcx
    jz      .Ladone\@
.La1loop\@:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .La1loop\@
.Ladone\@:

    addq    $8, %r11                /* next column of L (k+1)          */
    addq    %r9, %rdx               /* next row of R                   */
    decq    %r8
    jnz     .Lk\@

    addq    %r9, %r10               /* next row of O                   */
    decq    %rax
    jnz     .Lrow\@
.endm

/*----------------------------------------------------------------------
 * mm3
 *--------------------------------------------------------------------*/
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    /* stack argument offsets:
     *   144 = ret, 152 = A, 160 = B, 168 = F,
     *   176 = C, 184 = D, 192 = G      (after 6 pushes + 96 byte frame)
     */
    movq    %rdi,   0(%rsp)         /* ni                              */
    movq    %rsi,   8(%rsp)         /* nj                              */
    movq    %rdx,  16(%rsp)         /* nk                              */
    movq    %rcx,  24(%rsp)         /* nl                              */
    movq    %r8,   32(%rsp)         /* nm                              */
    movq    %r9,   40(%rsp)         /* E                               */
    movq    152(%rsp), %rax
    movq    %rax,  48(%rsp)         /* A                               */
    movq    160(%rsp), %rax
    movq    %rax,  56(%rsp)         /* B                               */
    movq    168(%rsp), %rax
    movq    %rax,  64(%rsp)         /* F                               */
    movq    176(%rsp), %rax
    movq    %rax,  72(%rsp)         /* C                               */
    movq    184(%rsp), %rax
    movq    %rax,  80(%rsp)         /* D                               */
    movq    192(%rsp), %rax
    movq    %rax,  88(%rsp)         /* G                               */

    /* ====================  E = A * B  ==================== */
    movq     0(%rsp), %r12          /* p   = ni                        */
    movq    16(%rsp), %r13          /* q   = nk                        */
    movq     8(%rsp), %r14          /* rc  = nj                        */
    movq    48(%rsp), %r15          /* L   = A                         */
    movq    56(%rsp), %rbx          /* R   = B                         */
    movq    40(%rsp), %rbp          /* O   = E                         */
    MMUL

    /* ====================  F = C * D  ==================== */
    movq     8(%rsp), %r12          /* p   = nj                        */
    movq    32(%rsp), %r13          /* q   = nm                        */
    movq    24(%rsp), %r14          /* rc  = nl                        */
    movq    72(%rsp), %r15          /* L   = C                         */
    movq    80(%rsp), %rbx          /* R   = D                         */
    movq    64(%rsp), %rbp          /* O   = F                         */
    MMUL

    /* ====================  G = E * F  ==================== */
    movq     0(%rsp), %r12          /* p   = ni                        */
    movq     8(%rsp), %r13          /* q   = nj                        */
    movq    24(%rsp), %r14          /* rc  = nl                        */
    movq    40(%rsp), %r15          /* L   = E                         */
    movq    64(%rsp), %rbx          /* R   = F                         */
    movq    88(%rsp), %rbp          /* O   = G                         */
    MMUL

    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
