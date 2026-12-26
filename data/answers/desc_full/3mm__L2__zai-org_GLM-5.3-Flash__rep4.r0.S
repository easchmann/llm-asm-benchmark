/*
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B)*(C*D).
 *   A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
 *   E: ni x nj (scratch, holds A*B), F: nj x nl (scratch, holds C*D)
 *   G: ni x nl (output)
 * All matrices row-major.
 *
 * Strategy: three general matrix-multiply kernels, each implemented as
 * dst = X(m x k) * Y(k x n), vectorized over the n (column) dimension
 * with AVX (4 doubles per block), with scalar handling of remainders.
 *
 * GNU assembler, AT&T syntax, System V AMD64.
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * MATMUL macro: dst(m x n) = X(m x k) * Y(k x n)
 * Reads all parameters from stack slots:
 *   [rsp+56]  M   (rows of dst / X)
 *   [rsp+64]  K   (cols of X / rows of Y)
 *   [rsp+72]  N   (cols of dst / Y)
 *   [rsp+80]  dst pointer
 *   [rsp+88]  X pointer
 *   [rsp+96]  Y pointer
 * dst row stride = N*8, Y row stride = N*8, X is advanced 8 bytes per k.
 * Clobbers: rbx, r12-r15, rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm4.
 */
.macro MATMUL
    mov     rdi, [rsp+56]            /* M */
    xor     ebx, ebx                 /* i = 0 */
1000\@:
    /* r14 = dst + i*N */
    mov     rax, [rsp+72]            /* N */
    mov     r14, [rsp+80]
    imul    rax, rbx
    add     r14, rax
    /* rsi = X + i*K  (start of row i of X) */
    mov     rax, [rsp+64]            /* K */
    mov     rsi, [rsp+88]
    imul    rax, rbx
    add     rsi, rax
    /* r13 = Y (walked forward by N*8 bytes per k step) */
    mov     r13, [rsp+96]
    /* r11 = N*8 bytes (Y row stride) */
    mov     r11, [rsp+72]
    shl     r11, 3

    /* ---- zero the dst row ---- */
    mov     r15, r14
    mov     rcx, [rsp+72]            /* N */
    mov     r9, rcx
    shr     r9, 2                    /* full 4-wide blocks */
    je      1030\@f
    vxorpd  ymm0, ymm0, ymm0
1010\@:
    vmovupd [r15], ymm0
    add     r15, 32
    dec     r9
    jne     1010\@b
1030\@:
    mov     r10, [rsp+72]
    and     r10, 3                   /* remainder */
    je      1050\@f
    vxorpd  xmm1, xmm1, xmm1
1040\@:
    movsd   [r15], xmm1
    add     r15, 8
    dec     r10
    jne     1040\@b
1050\@:

    /* ---- accumulate over k ---- */
    mov     r12, [rsp+64]            /* K */
    test    r12, r12
    jz      1090\@f
1060\@:
    vbroadcastsd ymm2, [rsi]         /* X[i,k] in all lanes */
    mov     r8, r13                  /* Y + k*N */
    mov     r15, r14                 /* dst row */
    mov     r9, [rsp+72]
    shr     r9, 2
    je      1080\@f
1070\@:
    vmulpd  ymm3, ymm2, [r8]
    vaddpd  ymm3, ymm3, [r15]
    vmovupd [r15], ymm3
    add     r8, 32
    add     r15, 32
    dec     r9
    jne     1070\@b
1080\@:
    mov     r10, [rsp+72]
    and     r10, 3
    je      1085\@f
1081\@:
    vmovsd  xmm3, [r8]
    vmulsd  xmm3, xmm3, xmm2
    vaddsd  xmm3, xmm3, [r15]
    vmovsd  [r15], xmm3
    add     r8, 8
    add     r15, 8
    dec     r10
    jne     1081\@b
1085\@:
    add     rsi, 8                   /* next element of X row */
    add     r13, r11                 /* next row of Y */
    dec     r12
    jne     1060\@b
1090\@:
    inc     rbx
    cmp     rbx, rdi
    jb      1000\@b
.endm

mm3:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 160

    /* Stack frame layout (rsp-relative):
     *   [rsp+0]   A      [rsp+8]   B      [rsp+16]  C
     *   [rsp+24]  D      [rsp+32]  F      [rsp+40]  G
     *   [rsp+48]  E
     *   [rsp+56]  M      [rsp+64]  K      [rsp+72]  N   (kernel params)
     *   [rsp+80]  dst    [rsp+88]  X      [rsp+96]  Y   (kernel params)
     *   [rsp+104] ni     [rsp+112] nj     [rsp+120] nk
     *   [rsp+128] nl     [rsp+136] nm
     */
    mov     [rsp+104], rdi           /* ni */
    mov     [rsp+112], rsi           /* nj */
    mov     [rsp+120], rdx           /* nk */
    mov     [rsp+128], rcx           /* nl */
    mov     [rsp+136], r8            /* nm */
    mov     [rsp+48], r9             /* E */
    mov     rax, [rbp+16]
    mov     [rsp+0], rax             /* A */
    mov     rax, [rbp+24]
    mov     [rsp+8], rax             /* B */
    mov     rax, [rbp+32]
    mov     [rsp+32], rax            /* F */
    mov     rax, [rbp+40]
    mov     [rsp+16], rax            /* C */
    mov     rax, [rbp+48]
    mov     [rsp+24], rax            /* D */
    mov     rax, [rbp+56]
    mov     [rsp+40], rax            /* G */

    /* ---------- Kernel 1: E[ni x nj] = A[ni x nk] * B[nk x nj] ---------- */
    mov     rax, [rsp+104]
    mov     [rsp+56], rax            /* M = ni */
    mov     rax, [rsp+120]
    mov     [rsp+64], rax            /* K = nk */
    mov     rax, [rsp+112]
    mov     [rsp+72], rax            /* N = nj */
    mov     rax, [rsp+48]
    mov     [rsp+80], rax            /* dst = E */
    mov     rax, [rsp+0]
    mov     [rsp+88], rax            /* X = A */
    mov     rax, [rsp+8]
    mov     [rsp+96], rax            /* Y = B */
    MATMUL

    /* ---------- Kernel 2: F[nj x nl] = C[nj x nm] * D[nm x nl] ---------- */
    mov     rax, [rsp+112]
    mov     [rsp+56], rax            /* M = nj */
    mov     rax, [rsp+136]
    mov     [rsp+64], rax            /* K = nm */
    mov     rax, [rsp+128]
    mov     [rsp+72], rax            /* N = nl */
    mov     rax, [rsp+32]
    mov     [rsp+80], rax            /* dst = F */
    mov     rax, [rsp+16]
    mov     [rsp+88], rax            /* X = C */
    mov     rax, [rsp+24]
    mov     [rsp+96], rax            /* Y = D */
    MATMUL

    /* ---------- Kernel 3: G[ni x nl] = E[ni x nj] * F[nj x nl] ---------- */
    mov     rax, [rsp+104]
    mov     [rsp+56], rax            /* M = ni */
    mov     rax, [rsp+112]
    mov     [rsp+64], rax            /* K = nj */
    mov     rax, [rsp+128]
    mov     [rsp+72], rax            /* N = nl */
    mov     rax, [rsp+40]
    mov     [rsp+80], rax            /* dst = G */
    mov     rax, [rsp+48]
    mov     [rsp+88], rax            /* X = E */
    mov     rax, [rsp+32]
    mov     [rsp+96], rax            /* Y = F */
    MATMUL

    vzeroupper
    add     rsp, 160
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size   mm3, .-mm3
