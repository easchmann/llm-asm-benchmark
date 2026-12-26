/*
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B)*(C*D).
 *   A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
 *   E: ni x nj (scratch, holds A*B), F: nj x nl (scratch, holds C*D)
 *   G: ni x nl (output, row-major)
 *
 * Strategy: three general matrix-multiply kernels, each implemented as
 * dst = X(m x k) * Y(k x n), vectorized over the n (column) dimension
 * with AVX (4 doubles per block), with scalar handling of remainders.
 * NB: all row offsets are computed in ELEMENTS first, then scaled by 8
 * to obtain the byte offset.
 *
 * GNU assembler, AT&T syntax, System V AMD64.
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * MATMUL macro: dst(m x n) = X(m x k) * Y(k x n)
 * Reads all parameters from stack slots:
 *   56(%rsp)  M   (rows of dst / X)
 *   64(%rsp)  K   (cols of X / rows of Y)
 *   72(%rsp)  N   (cols of dst / Y)
 *   80(%rsp)  dst pointer
 *   88(%rsp)  X pointer
 *   96(%rsp)  Y pointer
 * dst row stride = N*8 bytes, Y row stride = N*8 bytes,
 * X is advanced 8 bytes per k step.
 * Clobbers: rbx, r12-r15, rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm3.
 */
.macro MATMUL
    mov     56(%rsp), %rdi          /* M = number of output rows */
    xor     %ebx, %ebx              /* i = 0 */
1000\@:
    /* r14 = dst + i*N*8  (start of output row i) */
    mov     72(%rsp), %rax          /* N */
    mov     80(%rsp), %r14          /* dst */
    imul    %rbx, %rax              /* i*N elements */
    shl     $3, %rax                /* -> bytes */
    add     %rax, %r14
    /* rsi = X + i*K*8  (start of row i of X) */
    mov     64(%rsp), %rax          /* K */
    mov     88(%rsp), %rsi          /* X */
    imul    %rbx, %rax              /* i*K elements */
    shl     $3, %rax                /* -> bytes */
    add     %rax, %rsi
    /* r13 = Y (walked forward by N*8 bytes per k step) */
    mov     96(%rsp), %r13
    /* r11 = N*8 bytes (Y row stride) */
    mov     72(%rsp), %r11
    shl     $3, %r11

    /* ---- zero the dst row ---- */
    mov     %r14, %r15
    mov     72(%rsp), %rcx          /* N */
    mov     %rcx, %r9
    shr     $2, %r9                 /* full 4-wide blocks */
    je      1030\@f
    vxorpd  %ymm0, %ymm0, %ymm0
1010\@:
    vmovupd %ymm0, (%r15)
    add     $32, %r15
    dec     %r9
    jne     1010\@b
1030\@:
    mov     72(%rsp), %r10
    and     $3, %r10                /* remainder */
    je      1050\@f
    vxorpd  %xmm1, %xmm1, %xmm1
1040\@:
    movsd   %xmm1, (%r15)
    add     $8, %r15
    dec     %r10
    jne     1040\@b
1050\@:

    /* ---- accumulate over k ---- */
    mov     64(%rsp), %r12          /* K */
    test    %r12, %r12
    jz      1090\@f
1060\@:
    vbroadcastsd    (%rsi), %ymm2   /* X[i,k] in all lanes */
    mov     %r13, %r8               /* Y row k */
    mov     %r14, %r15              /* dst row i */
    mov     72(%rsp), %r9
    shr     $2, %r9
    je      1080\@f
1070\@:
    vmulpd  (%r8), %ymm2, %ymm3
    vaddpd  (%r15), %ymm3, %ymm3
    vmovupd %ymm3, (%r15)
    add     $32, %r8
    add     $32, %r15
    dec     %r9
    jne     1070\@b
1080\@:
    mov     72(%rsp), %r10
    and     $3, %r10
    je      1085\@f
1081\@:
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r15), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15)
    add     $8, %r8
    add     $8, %r15
    dec     %r10
    jne     1081\@b
1085\@:
    add     $8, %rsi                /* next element of X row */
    add     %r11, %r13              /* next row of Y */
    dec     %r12
    jne     1060\@b
1090\@:
    inc     %rbx
    cmp     %rdi, %rbx
    jb      1000\@b
.endm

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $144, %rsp

    /* Stack frame layout (rsp-relative):
     *   0(%rsp)   E      8(%rsp)   A      16(%rsp)  B
     *   24(%rsp)  C      32(%rsp)  D      40(%rsp)  F
     *   48(%rsp)  G
     *   56(%rsp)  M      64(%rsp)  K      72(%rsp)  N   (kernel params)
     *   80(%rsp)  dst    88(%rsp)  X      96(%rsp)  Y   (kernel params)
     *   104(%rsp) ni     112(%rsp) nj     120(%rsp) nk
     *   128(%rsp) nl     136(%rsp) nm
     */
    mov     %rdi, 104(%rsp)         /* ni */
    mov     %rsi, 112(%rsp)         /* nj */
    mov     %rdx, 120(%rsp)         /* nk */
    mov     %rcx, 128(%rsp)         /* nl */
    mov     %r8, 136(%rsp)          /* nm */
    mov     %r9, 0(%rsp)            /* E */
    mov     16(%rbp), %rax
    mov     %rax, 8(%rsp)           /* A */
    mov     24(%rbp), %rax
    mov     %rax, 16(%rsp)          /* B */
    mov     32(%rbp), %rax
    mov     %rax, 40(%rsp)          /* F */
    mov     40(%rbp), %rax
    mov     %rax, 24(%rsp)          /* C */
    mov     48(%rbp), %rax
    mov     %rax, 32(%rsp)          /* D */
    mov     56(%rbp), %rax
    mov     %rax, 48(%rsp)          /* G */

    /* ---------- Kernel 1: E[ni x nj] = A[ni x nk] * B[nk x nj] ---------- */
    mov     104(%rsp), %rax
    mov     %rax, 56(%rsp)          /* M = ni */
    mov     120(%rsp), %rax
    mov     %rax, 64(%rsp)          /* K = nk */
    mov     112(%rsp), %rax
    mov     %rax, 72(%rsp)          /* N = nj */
    mov     0(%rsp), %rax
    mov     %rax, 80(%rsp)          /* dst = E */
    mov     8(%rsp), %rax
    mov     %rax, 88(%rsp)          /* X = A */
    mov     16(%rsp), %rax
    mov     %rax, 96(%rsp)          /* Y = B */
    MATMUL

    /* ---------- Kernel 2: F[nj x nl] = C[nj x nm] * D[nm x nl] ---------- */
    mov     112(%rsp), %rax
    mov     %rax, 56(%rsp)          /* M = nj */
    mov     136(%rsp), %rax
    mov     %rax, 64(%rsp)          /* K = nm */
    mov     128(%rsp), %rax
    mov     %rax, 72(%rsp)          /* N = nl */
    mov     40(%rsp), %rax
    mov     %rax, 80(%rsp)          /* dst = F */
    mov     24(%rsp), %rax
    mov     %rax, 88(%rsp)          /* X = C */
    mov     32(%rsp), %rax
    mov     %rax, 96(%rsp)          /* Y = D */
    MATMUL

    /* ---------- Kernel 3: G[ni x nl] = E[ni x nj] * F[nj x nl] ---------- */
    mov     104(%rsp), %rax
    mov     %rax, 56(%rsp)          /* M = ni */
    mov     112(%rsp), %rax
    mov     %rax, 64(%rsp)          /* K = nj */
    mov     128(%rsp), %rax
    mov     %rax, 72(%rsp)          /* N = nl */
    mov     48(%rsp), %rax
    mov     %rax, 80(%rsp)          /* dst = G */
    mov     0(%rsp), %rax
    mov     %rax, 88(%rsp)          /* X = E */
    mov     40(%rsp), %rax
    mov     %rax, 96(%rsp)          /* Y = F */
    MATMUL

    vzeroupper
    add     $144, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm3, .-mm3
