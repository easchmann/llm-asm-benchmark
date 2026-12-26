/* lu - LU factorization with partial pivoting (row-major, 0-based)
 *
 * long lu(long n, double *A, long *ipiv)
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Uses SSE2/AVX/AVX2 only (no AVX-512), no external calls.
 */
    .text
    .globl  lu
    .p2align 4
lu:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi                /* r12 = n                 */
    mov     r13, rsi                /* r13 = A                 */
    mov     r14, rdx                /* r14 = ipiv              */
    xor     r15d, r15d              /* r15 = info = 0          */
    xor     ebx, ebx                /* rbx = k = 0             */
    movapd  xmm3, [rip + .LabsMask] /* xmm3 = |.|-mask         */

.Lkloop:
    cmp     rbx, r12
    jge     .Ldone

    /* ---------------- pivot search: p = argmax |A[i*n+k]| ---------------- */
    mov     rax, rbx                /* p = k                   */
    mov     r9, rbx
    imul    r9, r12
    add     r9, rbx                 /* r9 = p*n + k            */
    movsd   xmm0, [r13 + r9*8]
    andpd   xmm0, xmm3              /* fabs                    */
    mov     rcx, rbx
    inc     rcx                     /* i = k + 1               */
    mov     r8, rcx
    imul    r8, r12
    add     r8, rbx                 /* r8 = i*n + k            */
.Lpivloop:
    cmp     rcx, r12
    jge     .Lpivdone
    movsd   xmm1, [r13 + r8*8]
    andpd   xmm1, xmm3              /* fabs                    */
    ucomisd xmm1, xmm0
    jbe     .Lpivskip               /* |A[i,k]| <= |A[p,k]|    */
    mov     rax, rcx                /* p = i                   */
    movapd  xmm0, xmm1
    mov     r9, r8                  /* update p*n+k index      */
.Lpivskip:
    inc     rcx
    add     r8, r12
    jmp     .Lpivloop
.Lpivdone:
    mov     [r14 + rbx*8], rax      /* ipiv[k] = p             */
    movsd   xmm0, [r13 + r9*8]      /* pivot value A[p,k]      */

    /* ---------------- if (A[p*n+k] != 0.0) ---------------- */
    pxor    xmm4, xmm4
    ucomisd xmm0, xmm4
    jp      .Lnonzero               /* NaN compares != 0.0     */
    jne     .Lnonzero
    /* zero pivot: if (!info) info = k + 1; then fall through to update */
    test    r15, r15
    jnz     .Ltrailing
    lea     r15, [rbx+1]
    jmp     .Ltrailing

.Lnonzero:
    /* ---------------- swap rows k and p if p != k ---------------- */
    cmp     rax, rbx
    je      .Lnoswap
    mov     r8, rbx
    imul    r8, r12                 /* r8 = k*n                */
    mov     r9, rax
    imul    r9, r12                 /* r9 = p*n                */
    mov     rcx, r12                /* count = n               */
.Lswapvec:
    cmp     rcx, 4
    jl      .Lswaptail
    vmovupd ymm0, [r13 + r8*8]
    vmovupd ymm1, [r13 + r9*8]
    vmovupd [r13 + r8*8], ymm1
    vmovupd [r13 + r9*8], ymm0
    add     r8, 4
    add     r9, 4
    sub     rcx, 4
    jmp     .Lswapvec
.Lswaptail:
    test    rcx, rcx
    jz      .Lnoswap
.Lswapnxt:
    movsd   xmm0, [r13 + r8*8]
    movsd   xmm1, [r13 + r9*8]
    movsd   [r13 + r8*8], xmm1
    movsd   [r13 + r9*8], xmm0
    inc     r8
    inc     r9
    dec     rcx
    jnz     .Lswapnxt
.Lnoswap:
    /* ---------------- A[i*n+k] /= A[k*n+k], i = k+1..n-1 ---------------- */
    mov     r8, rbx
    imul    r8, r12
    add     r8, rbx                 /* r8 = k*n + k            */
    movsd   xmm1, [r13 + r8*8]      /* divisor                 */
    mov     rcx, r12
    sub     rcx, rbx
    dec     rcx                     /* count = n - k - 1       */
    test    rcx, rcx
    jz      .Ltrailing
.Ldivnxt:
    add     r8, r12                 /* next row                */
    movsd   xmm0, [r13 + r8*8]
    divsd   xmm0, xmm1
    movsd   [r13 + r8*8], xmm0
    dec     rcx
    jnz     .Ldivnxt

    /* ---------------- rank-1 update (runs in all cases) ---------------- */
.Ltrailing:
    mov     rcx, r12
    sub     rcx, rbx
    dec     rcx                     /* outer count = n - k - 1 */
    test    rcx, rcx
    jz      .Lkdone
    mov     r8, rbx
    imul    r8, r12
    add     r8, rbx                 /* r8 = i*n + k, i = k+1   */
.Louti:
    movsd   xmm0, [r13 + r8*8]      /* m = A[i*n+k]            */
    vbroadcastsd ymm0, xmm0
    lea     r9, [r8+1]              /* r9 = i*n + k + 1        */
    mov     rsi, rbx
    imul    rsi, r12
    inc     rsi                     /* rsi = k*n + k + 1       */
    mov     rdx, rcx                /* inner count = n - k - 1 */
.Linvec:
    cmp     rdx, 4
    jl      .Lintail
    vmovupd ymm1, [r13 + r9*8]
    vmulpd  ymm2, ymm0, [r13 + rsi*8]
    vsubpd  ymm1, ymm1, ymm2
    vmovupd [r13 + r9*8], ymm1
    add     r9, 4
    add     rsi, 4
    sub     rdx, 4
    jmp     .Linvec
.Lintail:
    test    rdx, rdx
    jz      .Linext
.Linnxt:
    movsd   xmm1, [r13 + r9*8]
    movsd   xmm2, [r13 + rsi*8]
    mulsd   xmm2, xmm0
    subsd   xmm1, xmm2
    movsd   [r13 + r9*8], xmm1
    inc     r9
    inc     rsi
    dec     rdx
    jnz     .Linnxt
.Linext:
    add     r8, r12                 /* next row i              */
    dec     rcx
    jnz     .Louti

.Lkdone:
    inc     rbx                     /* k++                     */
    cmp     rbx, r12
    jl      .Lkloop

.Ldone:
    mov     rax, r15                /* return info             */
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

    .section .rodata
    .align 16
.LabsMask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
