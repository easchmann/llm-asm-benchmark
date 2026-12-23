/* call-id: 189698 */
/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E = A * B      (ni x nk) * (nk x nj) -> ni x nj
 *   F = C * D      (nj x nm) * (nm x nl) -> nj x nl
 *   G = E * F      (ni x nj) * (nj x nl) -> ni x nl
 *
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text

/*
 * MATMUL macro:  dest[M x N] = Aptr[M x K] * Bptr[K x N]   (row major)
 *
 * Inputs:
 *   %rdi = M, %rsi = K, %rdx = N
 *   %rcx = dest pointer
 *   %r8  = A pointer
 *   %r9  = B pointer
 *
 * Clobbers: rax, rbx, rcx, rdx, rsi, rdi, rbp, r8-r15, ymm0-ymm8
 *
 * Strategy: for each row i, block the output row into chunks of 16 / 4 / 1
 * doubles, keeping the accumulators in registers across the whole k loop.
 */
    .macro MATMUL
    mov     %rcx, %r11              /* r11 = current dest row            */
    mov     %r8,  %r12              /* r12 = current A row               */
    mov     %r9,  %r8               /* r8  = B base                      */
    mov     %rdi, %r10              /* r10 = remaining rows              */
    mov     %rdx, %r13
    shl     $3,   %r13              /* r13 = N*8  (B row stride, bytes)  */
    mov     %rsi, %r14
    shl     $3,   %r14              /* r14 = K*8  (A row stride, bytes)  */
    mov     %rdx, %rcx
    and     $-16, %rdx
    shl     $3,   %rdx              /* rdx = (N & ~15)*8  -> 16-wide end */
    and     $-4,  %rcx
    shl     $3,   %rcx              /* rcx = (N & ~3)*8   -> 4-wide end  */

    test    %r10, %r10
    jle     .Lmmdone\@

.Lmmrow\@:
    xor     %rax, %rax              /* rax = byte offset within the row  */

    /* ---------------- 16 doubles per iteration ---------------- */
    cmp     %rdx, %rax
    jge     .Lmmj16end\@
.Lmmj16\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    mov     %rsi, %rbx              /* k counter                         */
    mov     %r12, %r15              /* A running pointer                 */
    lea     (%r8,%rax), %rbp        /* B running pointer                 */
.Lmmk16\@:
    vbroadcastsd (%r15), %ymm4
    vmulpd    (%rbp), %ymm4, %ymm5
    vmulpd  32(%rbp), %ymm4, %ymm6
    vmulpd  64(%rbp), %ymm4, %ymm7
    vmulpd  96(%rbp), %ymm4, %ymm8
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    add     $8,   %r15
    add     %r13, %rbp
    dec     %rbx
    jnz     .Lmmk16\@
    vmovupd %ymm0,   (%r11,%rax)
    vmovupd %ymm1, 32(%r11,%rax)
    vmovupd %ymm2, 64(%r11,%rax)
    vmovupd %ymm3, 96(%r11,%rax)
    add     $128, %rax
    cmp     %rdx, %rax
    jl      .Lmmj16\@
.Lmmj16end\@:

    /* ---------------- 4 doubles per iteration ---------------- */
    cmp     %rcx, %rax
    jge     .Lmmj4end\@
.Lmmj4\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rsi, %rbx
    mov     %r12, %r15
    lea     (%r8,%rax), %rbp
.Lmmk4\@:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $8,   %r15
    add     %r13, %rbp
    dec     %rbx
    jnz     .Lmmk4\@
    vmovupd %ymm0, (%r11,%rax)
    add     $32,  %rax
    cmp     %rcx, %rax
    jl      .Lmmj4\@
.Lmmj4end\@:

    /* ---------------- scalar tail ---------------- */
    cmp     %r13, %rax
    jge     .Lmmj1end\@
.Lmmj1\@:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rsi, %rbx
    mov     %r12, %r15
    lea     (%r8,%rax), %rbp
.Lmmk1\@:
    vmovsd  (%r15), %xmm4
    vmulsd  (%rbp), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    add     $8,   %r15
    add     %r13, %rbp
    dec     %rbx
    jnz     .Lmmk1\@
    vmovsd  %xmm0, (%r11,%rax)
    add     $8,   %rax
    cmp     %r13, %rax
    jl      .Lmmj1\@
.Lmmj1end\@:

    add     %r13, %r11              /* next dest row                     */
    add     %r14, %r12              /* next A row                        */
    dec     %r10
    jnz     .Lmmrow\@
.Lmmdone\@:
    .endm


    .globl  mm3
    .type   mm3, @function
    .align  16
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    /*
     * incoming stack arguments (after 48 bytes of pushes + 64 bytes frame):
     *   A = 120(%rsp)  B = 128(%rsp)  F = 136(%rsp)
     *   C = 144(%rsp)  D = 152(%rsp)  G = 160(%rsp)
     *
     * local slots:
     *   0: ni   8: nj  16: nk  24: nl  32: nm
     *  40: E   48: F   56: G
     */
    mov     %rdi,   (%rsp)          /* ni */
    mov     %rsi,  8(%rsp)          /* nj */
    mov     %rdx, 16(%rsp)          /* nk */
    mov     %rcx, 24(%rsp)          /* nl */
    mov     %r8,  32(%rsp)          /* nm */
    mov     %r9,  40(%rsp)          /* E  */
    mov     136(%rsp), %rax         /* F  */
    mov     %rax, 48(%rsp)
    mov     160(%rsp), %rax         /* G  */
    mov     %rax, 56(%rsp)

    /* ---- E = A * B : (ni x nk) * (nk x nj) ---- */
    mov       (%rsp), %rdi          /* M = ni */
    mov     16(%rsp), %rsi          /* K = nk */
    mov      8(%rsp), %rdx          /* N = nj */
    mov     40(%rsp), %rcx          /* dest = E */
    mov     120(%rsp), %r8          /* A */
    mov     128(%rsp), %r9          /* B */
    MATMUL

    /* ---- F = C * D : (nj x nm) * (nm x nl) ---- */
    mov      8(%rsp), %rdi          /* M = nj */
    mov     32(%rsp), %rsi          /* K = nm */
    mov     24(%rsp), %rdx          /* N = nl */
    mov     48(%rsp), %rcx          /* dest = F */
    mov     144(%rsp), %r8          /* C */
    mov     152(%rsp), %r9          /* D */
    MATMUL

    /* ---- G = E * F : (ni x nj) * (nj x nl) ---- */
    mov       (%rsp), %rdi          /* M = ni */
    mov      8(%rsp), %rsi          /* K = nj */
    mov     24(%rsp), %rdx          /* N = nl */
    mov     56(%rsp), %rcx          /* dest = G */
    mov     40(%rsp), %r8           /* E */
    mov     48(%rsp), %r9           /* F */
    MATMUL

    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
