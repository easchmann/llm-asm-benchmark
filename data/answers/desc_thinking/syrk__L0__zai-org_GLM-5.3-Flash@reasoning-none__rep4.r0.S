/*
 * void syrk(long n, long m, double alpha, double beta, double *C,
 *           const double *A)
 *
 * C is n x n (row-major), A is n x m (row-major).  Per row i:
 *
 *     for j = 0..i   : C[i*n+j] *= beta
 *     for k = 0..m-1 : for j = 0..i :
 *                          C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]
 *
 * Only the lower triangle (j <= i) of C is modified; the operations are
 * performed in exactly the same order as the reference C loops, so results
 * are bit-identical (separate mul/add, no FMA fusion).
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, no external calls.
 * A 256-bit AVX path is selected after a runtime CPUID/XGETBV check;
 * a pure SSE2 scalar fallback keeps the function safe on any x86-64 CPU.
 *
 * Argument registers on entry:
 *   n=%rdi  m=%rsi  alpha=%xmm0  beta=%xmm1  C=%rdx  A=%rcx
 *
 * Stack frame (after 6 pushes + sub):
 *   (%rsp)      t = alpha*A[i,k] scratch
 *   16(%rsp)    beta
 *   32(%rsp)    saved C pointer
 *   40(%rsp)    saved A pointer
 *
 * Register map (AVX path):
 *   %r15 n   %rbx m   %r12 i   %rdi 8n   %rbp 8m
 *   %rcx A base   %r13 C row base (row i)   %r14 A row base (row i)
 *   %r8/%r9/%r10 A scan pointers, %rdx C scan pointer, %r11 count
 *   %rsi k counter   %rax scratch
 *   xmm8 alpha   ymm9 beta^4   ymm1 t = alpha*A[i,k]
 */

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    endbr64
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %rbp
    sub     $48, %rsp

    /* cpuid clobbers rdx/rcx, so stash C and A first */
    mov     %rdx, 32(%rsp)
    mov     %rcx, 40(%rsp)

    /* ---- runtime AVX detection ------------------------------------ */
    mov     $1, %eax
    cpuid
    and     $0x18000000, %ecx       /* OSXSAVE(bit27) | AVX(bit28) */
    cmp     $0x18000000, %ecx
    jne     .Lscalar
    xor     %ecx, %ecx
    xgetbv                          /* read XCR0 into edx:eax */
    and     $0x6, %eax              /* XMM and YMM state must be enabled */
    cmp     $0x6, %eax
    jne     .Lscalar

    /* ==================== AVX path ================================= */
    mov     %rdi, %r15              /* r15 = n */
    mov     %rsi, %rbx              /* rbx = m */
    mov     32(%rsp), %r13          /* r13 = C row base (i = 0) */
    mov     40(%rsp), %rcx          /* rcx = A base */
    mov     %rcx, %r14              /* r14 = A row base (i = 0) */
    vmovapd %xmm0, %xmm8            /* xmm8 = alpha */
    vmovsd  %xmm1, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm9    /* ymm9 = beta in all lanes */
    shl     $3, %rdi                /* rdi = 8n */
    mov     %rbx, %rbp
    shl     $3, %rbp                /* rbp = 8m */
    xor     %r12, %r12              /* i = 0 */

.Liloop:
    cmp     %r15, %r12
    jge     .Ldone

    /* ---- multiply C[i*n .. i*n+i] by beta ------------------------- */
    mov     %r13, %rdx              /* rdx = scan pointer in the row */
    lea     1(%r12), %r11           /* r11 = elements remaining */
.Lbchunk:
    cmp     $4, %r11
    jb      .Lbtail
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    add     $32, %rdx
    sub     $4, %r11
    jmp     .Lbchunk
.Lbtail:
    test    %r11, %r11
    jz      .Lkinit
.Lbtloop:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add     $8, %rdx
    dec     %r11
    jnz     .Lbtloop

    /* ---- k loop: C[i,j] += (alpha*A[i,k]) * A[j,k] ----------------- */
.Lkinit:
    xor     %rsi, %rsi              /* k = 0 */
.Lkloop:
    cmp     %rbx, %rsi
    jge     .Lkdone

    vmovsd  (%r14,%rsi,8), %xmm2    /* A[i,k] */
    vmulsd  %xmm2, %xmm8, %xmm2     /* xmm2 = alpha * A[i,k] */
    vmovsd  %xmm2, (%rsp)
    vbroadcastsd (%rsp), %ymm1      /* ymm1 = t = alpha*A[i,k] */

    lea     (%rcx,%rsi,8), %r8      /* r8 = A + 8k = &A[j*m+k], j = 0 */
    mov     %r13, %rdx              /* rdx = &C[i*n+j],   j = 0 */
    lea     1(%r12), %r11           /* r11 = elements remaining */

.Ljchunk:
    cmp     $4, %r11
    jb      .Ljtail
    vmovsd  (%r8), %xmm2            /* A[j,   k] */
    vmovsd  (%r8,%rbp), %xmm3       /* A[j+1, k] */
    lea     (%r8,%rbp,2), %r9
    vmovsd  (%r9), %xmm4            /* A[j+2, k] */
    lea     (%r9,%rbp), %r10
    vmovsd  (%r10), %xmm5           /* A[j+3, k] */
    vunpcklpd %xmm3, %xmm2, %xmm2   /*  {A[j,k],   A[j+1,k]} */
    vunpcklpd %xmm5, %xmm4, %xmm4   /*  {A[j+2,k], A[j+3,k]} */
    vinsertf128 $1, %xmm4, %ymm2, %ymm2   /* {A[j..j+3, k]} */
    vmulpd  %ymm2, %ymm1, %ymm0     /* t * A[j..j+3, k] */
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3     /* C[j..j+3] += t * A[j..j+3, k] */
    vmovupd %ymm3, (%rdx)
    add     $32, %rdx
    lea     (%r8,%rbp,4), %r8       /* advance A pointer by 4 rows */
    sub     $4, %r11
    jmp     .Ljchunk
.Ljtail:
    test    %r11, %r11
    jz      .Lknext
.Ljtloop:
    vmovsd  (%r8), %xmm2            /* A[j,k] */
    vmulsd  %xmm2, %xmm1, %xmm3     /* t * A[j,k] */
    vmovsd  (%rdx), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx)
    add     $8, %rdx
    add     %rbp, %r8
    dec     %r11
    jnz     .Ljtloop
.Lknext:
    inc     %rsi
    jmp     .Lkloop
.Lkdone:
    add     %rdi, %r13              /* advance to next C row */
    add     %rbp, %r14              /* advance to next A row */
    inc     %r12
    jmp     .Liloop

.Ldone:
    vzeroupper
    add     $48, %rsp
    pop     %rbp
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    ret

    /* ==================== scalar (SSE2) fallback ==================== */
.Lscalar:
    mov     %rdi, %r15              /* n */
    mov     %rsi, %r14              /* m */
    mov     32(%rsp), %r13          /* C */
    mov     40(%rsp), %r12          /* A */
    mov     %r14, %rsi
    shl     $3, %rsi                /* rsi = 8m */
    xor     %rbp, %rbp              /* i = 0 */

.LSiloop:
    cmp     %r15, %rbp
    jge     .LSdone
    mov     %rbp, %rax
    imul    %r15, %rax              /* i*n */
    lea     (%r13,%rax,8), %rcx     /* C row base */
    mov     %rbp, %rax
    imul    %r14, %rax              /* i*m */
    lea     (%r12,%rax,8), %r11     /* A row base */

    mov     %rcx, %r8               /* beta scaling */
    xor     %r9, %r9
.LSbloop:
    cmp     %rbp, %r9
    jg      .LSbdone
    movsd   (%r8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8)
    add     $8, %r8
    inc     %r9
    jmp     .LSbloop
.LSbdone:
    xor     %rbx, %rbx              /* k = 0 */
.LSkloop:
    cmp     %r14, %rbx
    jge     .LSkdone
    movsd   (%r11,%rbx,8), %xmm2    /* A[i,k] */
    mulsd   %xmm0, %xmm2            /* xmm2 = alpha * A[i,k] */
    lea     (%r12,%rbx,8), %rax     /* rax = A + 8k */
    mov     %rcx, %r10              /* r10 = C scan pointer */
    xor     %r9, %r9
.LSjloop:
    cmp     %rbp, %r9
    jg      .LSjdone
    movsd   (%rax), %xmm3           /* A[j,k] */
    mulsd   %xmm2, %xmm3            /* t * A[j,k] */
    movsd   (%r10), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r10)
    add     %rsi, %rax              /* next A row (8m) */
    add     $8, %r10
    inc     %r9
    jmp     .LSjloop
.LSjdone:
    inc     %rbx
    jmp     .LSkloop
.LSkdone:
    inc     %rbp
    jmp     .LSiloop
.LSdone:
    add     $48, %rsp
    pop     %rbp
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
