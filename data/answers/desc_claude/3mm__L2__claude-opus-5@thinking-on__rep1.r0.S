/* mm3.S -- G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *  E (ni x nj) = A (ni x nk) * B (nk x nj)
 *  F (nj x nl) = C (nj x nm) * D (nm x nl)
 *  G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices row-major.  AVX (no FMA, no AVX-512).
 */

    .text
    .globl  mm3
    .type   mm3, @function

/* ------------------------------------------------------------------
 * KERNEL:  out(m x n) = X(m x k) * Y(k x n)
 *
 * Entry register contract:
 *   %rbx = m            (rows of X / out)
 *   %rsi = k            (cols of X / rows of Y)
 *   %rcx = n            (cols of Y / out)
 *   %r10 = n*8          (row stride of Y and of out, in bytes)
 *   %rdx = k*8          (row stride of X, in bytes)
 *   %rbp = X base pointer
 *   %r9  = Y base pointer
 *   %r11 = out base pointer
 *
 * Clobbers all general registers except %rsp (and the frame slots).
 *
 * Loop order: outer over blocks of columns (16 / 8 / 4 / 1), then over
 * rows, innermost over k with the output block held in ymm accumulators.
 * ------------------------------------------------------------------ */
.macro KERNEL
    testq   %rbx, %rbx
    jle     900f
    testq   %rcx, %rcx
    jle     900f
    movq    %r9, %r12                   /* Y block base */

/* ---------------- 16 columns at a time ---------------- */
100:
    cmpq    $16, %rcx
    jb      200f
    movq    %rbx, %rdi                  /* row counter      */
    movq    %rbp, %r8                   /* current X row    */
    movq    %r11, %rax                  /* current out row  */
110:
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm8, %ymm8, %ymm8
    movq    %r12, %r14                  /* Y walker */
    movq    %r8,  %r15                  /* X walker */
    movq    %rsi, %r13                  /* p counter */
120:
    vbroadcastsd (%r15), %ymm0
    vmulpd  (%r14),   %ymm0, %ymm4
    vmulpd  32(%r14), %ymm0, %ymm5
    vmulpd  64(%r14), %ymm0, %ymm6
    vmulpd  96(%r14), %ymm0, %ymm7
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm7, %ymm8, %ymm8
    addq    $8, %r15
    addq    %r10, %r14
    decq    %r13
    jnz     120b
    vmovupd %ymm1, (%rax)
    vmovupd %ymm2, 32(%rax)
    vmovupd %ymm3, 64(%rax)
    vmovupd %ymm8, 96(%rax)
    addq    %rdx, %r8
    addq    %r10, %rax
    decq    %rdi
    jnz     110b
    addq    $128, %r12
    addq    $128, %r11
    subq    $16, %rcx
    jmp     100b

/* ---------------- 8 columns ---------------- */
200:
    cmpq    $8, %rcx
    jb      300f
    movq    %rbx, %rdi
    movq    %rbp, %r8
    movq    %r11, %rax
210:
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %r12, %r14
    movq    %r8,  %r15
    movq    %rsi, %r13
220:
    vbroadcastsd (%r15), %ymm0
    vmulpd  (%r14),   %ymm0, %ymm4
    vmulpd  32(%r14), %ymm0, %ymm5
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $8, %r15
    addq    %r10, %r14
    decq    %r13
    jnz     220b
    vmovupd %ymm1, (%rax)
    vmovupd %ymm2, 32(%rax)
    addq    %rdx, %r8
    addq    %r10, %rax
    decq    %rdi
    jnz     210b
    addq    $64, %r12
    addq    $64, %r11
    subq    $8, %rcx

/* ---------------- 4 columns ---------------- */
300:
    cmpq    $4, %rcx
    jb      400f
    movq    %rbx, %rdi
    movq    %rbp, %r8
    movq    %r11, %rax
310:
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %r12, %r14
    movq    %r8,  %r15
    movq    %rsi, %r13
320:
    vbroadcastsd (%r15), %ymm0
    vmulpd  (%r14), %ymm0, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $8, %r15
    addq    %r10, %r14
    decq    %r13
    jnz     320b
    vmovupd %ymm1, (%rax)
    addq    %rdx, %r8
    addq    %r10, %rax
    decq    %rdi
    jnz     310b
    addq    $32, %r12
    addq    $32, %r11
    subq    $4, %rcx

/* ---------------- leftover single columns ---------------- */
400:
    testq   %rcx, %rcx
    jz      900f
410:
    movq    %rbx, %rdi
    movq    %rbp, %r8
    movq    %r11, %rax
420:
    vxorpd  %xmm1, %xmm1, %xmm1
    movq    %r12, %r14
    movq    %r8,  %r15
    movq    %rsi, %r13
430:
    vmovsd  (%r15), %xmm0
    vmulsd  (%r14), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    addq    $8, %r15
    addq    %r10, %r14
    decq    %r13
    jnz     430b
    vmovsd  %xmm1, (%rax)
    addq    %rdx, %r8
    addq    %r10, %rax
    decq    %rdi
    jnz     420b
    addq    $8, %r12
    addq    $8, %r11
    decq    %rcx
    jnz     410b
900:
.endm

/* ------------------------------------------------------------------ */
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    /* ---- stash all arguments in the frame ----
     * local slots:
     *   0: ni   8: nj  16: nk  24: nl  32: nm  40: E
     *  48: A   56: B   64: F   72: C   80: D   88: G
     * incoming stack args are at 160..200(%rsp)
     */
    movq    %rdi, 0(%rsp)               /* ni */
    movq    %rsi, 8(%rsp)               /* nj */
    movq    %rdx, 16(%rsp)              /* nk */
    movq    %rcx, 24(%rsp)              /* nl */
    movq    %r8,  32(%rsp)              /* nm */
    movq    %r9,  40(%rsp)              /* E  */
    movq    160(%rsp), %rax
    movq    %rax, 48(%rsp)              /* A */
    movq    168(%rsp), %rax
    movq    %rax, 56(%rsp)              /* B */
    movq    176(%rsp), %rax
    movq    %rax, 64(%rsp)              /* F */
    movq    184(%rsp), %rax
    movq    %rax, 72(%rsp)              /* C */
    movq    192(%rsp), %rax
    movq    %rax, 80(%rsp)              /* D */
    movq    200(%rsp), %rax
    movq    %rax, 88(%rsp)              /* G */

    /* -------- E = A * B    (m=ni, k=nk, n=nj) -------- */
    movq    0(%rsp),  %rbx              /* m = ni */
    movq    16(%rsp), %rsi              /* k = nk */
    movq    8(%rsp),  %rcx              /* n = nj */
    movq    %rcx, %r10
    shlq    $3, %r10                    /* n*8 */
    movq    %rsi, %rdx
    shlq    $3, %rdx                    /* k*8 */
    movq    48(%rsp), %rbp              /* X = A */
    movq    56(%rsp), %r9               /* Y = B */
    movq    40(%rsp), %r11              /* out = E */
    KERNEL

    /* -------- F = C * D    (m=nj, k=nm, n=nl) -------- */
    movq    8(%rsp),  %rbx              /* m = nj */
    movq    32(%rsp), %rsi              /* k = nm */
    movq    24(%rsp), %rcx              /* n = nl */
    movq    %rcx, %r10
    shlq    $3, %r10
    movq    %rsi, %rdx
    shlq    $3, %rdx
    movq    72(%rsp), %rbp              /* X = C */
    movq    80(%rsp), %r9               /* Y = D */
    movq    64(%rsp), %r11              /* out = F */
    KERNEL

    /* -------- G = E * F    (m=ni, k=nj, n=nl) -------- */
    movq    0(%rsp),  %rbx              /* m = ni */
    movq    8(%rsp),  %rsi              /* k = nj */
    movq    24(%rsp), %rcx              /* n = nl */
    movq    %rcx, %r10
    shlq    $3, %r10
    movq    %rsi, %rdx
    shlq    $3, %rdx
    movq    40(%rsp), %rbp              /* X = E */
    movq    64(%rsp), %r9               /* Y = F */
    movq    88(%rsp), %r11              /* out = G */
    KERNEL

    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
