/* lu - LU factorization with partial pivoting (row-major, 0-based)
 *
 * long lu(long n, double *A, long *ipiv)
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 */
    .text
    .globl  lu
    .p2align 4
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10

    mov     %rdi, %r12              /* %r12 = n               */
    mov     %rsi, %r13              /* %r13 = A               */
    mov     %rdx, %r14              /* %r14 = ipiv            */
    xor     %eax, %eax
    mov     %rax, %r15              /* info = 0               */
    xor     %ebx, %ebx              /* k = 0                  */
    pcmpeqd %xmm3, %xmm3
    psrlq   $1, %xmm3               /* abs mask 0x7fff...     */

.Lkloop:
    cmp     %r12, %rbx
    jge     .Ldone

    /* ---------------- pivot search ---------------- */
    mov     %rbx, %rax              /* p = k                  */
    mov     %rbx, %r9
    imul    %r12, %r9
    add     %rbx, %r9               /* %r9 = p*n + k          */
    movsd   (%r13,%r9,8), %xmm0
    andpd   %xmm3, %xmm0
    mov     %rbx, %rcx
    inc     %rcx                    /* i = k + 1              */
    mov     %rcx, %r8
    imul    %r12, %r8
    add     %rbx, %r8               /* %r8 = i*n + k          */
.Lpiv:
    cmp     %r12, %rcx
    jge     .Lpivdone
    movsd   (%r13,%r8,8), %xmm1
    andpd   %xmm3, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lpivskip               /* |A[i,k]| <= |A[p,k]|   */
    mov     %rcx, %rax              /* p = i                  */
    movapd  %xmm1, %xmm0
    mov     %r8, %r9
.Lpivskip:
    inc     %rcx
    add     %r12, %r8
    jmp     .Lpiv
.Lpivdone:
    mov     %rax, (%r14,%rbx,8)     /* ipiv[k] = p            */
    movsd   (%r13,%r9,8), %xmm0     /* pivot value A[p,k]     */

    /* ---------------- if (A[p*n+k] != 0.0) ---------------- */
    pxor    %xmm4, %xmm4
    ucomisd %xmm4, %xmm0
    jp      .Lnonzero               /* NaN -> unordered       */
    jne     .Lnonzero
    test    %r15, %r15              /* zero pivot             */
    jnz     .Ltrailing
    lea     1(%rbx), %r15           /* info = k + 1           */
    jmp     .Ltrailing

.Lnonzero:
    /* ---------------- swap rows k and p ---------------- */
    cmp     %rbx, %rax
    je      .Lnoswap
    mov     %rbx, %r8
    imul    %r12, %r8               /* %r8 = k*n              */
    mov     %rax, %r9
    imul    %r12, %r9               /* %r9 = p*n              */
    mov     %r12, %rcx
.Lswapvec:
    cmp     $4, %rcx
    jl      .Lswaptail
    vmovupd (%r13,%r8,8), %ymm0
    vmovupd (%r13,%r9,8), %ymm1
    vmovupd %ymm1, (%r13,%r8,8)
    vmovupd %ymm0, (%r13,%r9,8)
    add     $4, %r8
    add     $4, %r9
    sub     $4, %rcx
    jmp     .Lswapvec
.Lswaptail:
    test    %rcx, %rcx
    jz      .Lnoswap
.Lswapnxt:
    movsd   (%r13,%r8,8), %xmm0
    movsd   (%r13,%r9,8), %xmm1
    movsd   %xmm1, (%r13,%r8,8)
    movsd   %xmm0, (%r13,%r9,8)
    inc     %r8
    inc     %r9
    dec     %rcx
    jnz     .Lswapnxt
.Lnoswap:
    /* ---------------- A[i*n+k] /= A[k*n+k] ---------------- */
    mov     %rbx, %r8
    imul    %r12, %r8
    add     %rbx, %r8               /* %r8 = k*n + k          */
    movsd   (%r13,%r8,8), %xmm1     /* divisor                */
    mov     %r12, %rcx
    sub     %rbx, %rcx
    dec     %rcx                    /* count = n - k - 1      */
    test    %rcx, %rcx
    jz      .Ltrailing
.Ldivnxt:
    add     %r12, %r8
    movsd   (%r13,%r8,8), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%r8,8)
    dec     %rcx
    jnz     .Ldivnxt

    /* ---------------- rank-1 update (always runs) ---------------- */
.Ltrailing:
    mov     %r12, %r10
    sub     %rbx, %r10
    dec     %r10                    /* %r10 = n - k - 1       */
    jle     .Lknext
    mov     %rbx, %r8
    imul    %r12, %r8
    add     %rbx, %r8               /* %r8 = k*n + k          */
    add     %r12, %r8               /* %r8 = i*n + k, i = k+1 */
.Louti:
    movsd   (%r13,%r8,8), %xmm0     /* m = A[i*n+k]           */
    vbroadcastsd %xmm0, %ymm0
    lea     1(%r8), %r9             /* %r9 = i*n + k + 1      */
    mov     %rbx, %rsi
    imul    %r12, %rsi
    inc     %rsi                    /* %rsi = k*n + k + 1     */
    mov     %r10, %rdx              /* inner count = n-k-1 (fixed every row) */
.Linvec:
    cmp     $4, %rdx
    jl      .Lintail
    vmovupd (%r13,%r9,8), %ymm1
    vmulpd  (%r13,%rsi,8), %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r9,8)
    add     $4, %r9
    add     $4, %rsi
    sub     $4, %rdx
    jmp     .Linvec
.Lintail:
    test    %rdx, %rdx
    jz      .Linext
.Linnxt:
    movsd   (%r13,%r9,8), %xmm1
    movsd   (%r13,%rsi,8), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r13,%r9,8)
    inc     %r9
    inc     %rsi
    dec     %rdx
    jnz     .Linnxt
.Linext:
    add     %r12, %r8               /* next row i             */
    dec     %r10
    jnz     .Louti

.Lknext:
    inc     %rbx
    jmp     .Lkloop

.Ldone:
    mov     %r15, %rax
    vzeroupper
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
