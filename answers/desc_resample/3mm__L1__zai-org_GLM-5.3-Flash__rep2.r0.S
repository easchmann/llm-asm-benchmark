/*
 * mm3.S — GNU assembler, AT&T syntax, x86-64 System V (Linux).
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes:
 *   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
 *   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
 *   G = E * F   (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices are row-major. Uses AVX (256-bit) vectorized inner j-loops
 * over 4 doubles per block, plus a scalar tail; AVX2 is used for
 * vbroadcastsd. No AVX-512, no external calls.
 *
 * Argument mapping (System V):
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
 *   stack: A, B, F, C, D, G
 */

    .text
    .globl mm3
    .type  mm3, @function
    .align 16

/*
 * Macro: matrix multiply, Dst = Lhs * Rhs, all double, row-major.
 * Assumes on entry:
 *   r10 = number of rows of Dst / rows of Lhs
 *   r11 = number of columns of Dst / columns of Rhs (also Rhs row stride)
 *   r12 = inner dimension (also Lhs row stride)
 *   r13 = Dst pointer
 *   r14 = Lhs pointer
 *   r15 = Rhs pointer
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8-r12, ymm0-ymm2.
 */
.macro MKER
    mov    %r14, %rsi                /* rsi = current Lhs row pointer          */
    mov    %r13, %rdx                /* rdx = current Dst row pointer          */
    mov    %r11, %r13
    and    $-4, %r13                 /* full = nj & ~3 (whole 4-wide blocks)   */
    shl    $3, %r13                  /* full in bytes                          */
    xor    %edi, %edi                /* i = 0                                  */
9:
    xor    %ecx, %ecx                /* column byte offset = 0                 */
    test   %r13, %r13
    jz     7f                        /* less than one full 4-wide block        */
5:                                   /* --- vector j-block loop ---            */
    vxorpd %ymm0, %ymm0, %ymm0       /* acc = 0                                */
    xor    %r8d, %r8d                /* k = 0                                  */
    mov    %r15, %r9                 /* r9 = Rhs row pointer for k             */
3:                                   /* --- accumulate over k ---              */
    vbroadcastsd (%rsi,%r8,8), %ymm1 /* Lhs[i][k]                              */
    vmovupd    (%r9,%rcx,1), %ymm2   /* Rhs[k][j .. j+3]                       */
    vmulpd     %ymm1, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0   /* acc += Lhs[i][k] * Rhs[k][j..j+3]      */
    lea    (%r9,%r11,8), %r9         /* next Rhs row                           */
    inc    %r8
    cmp    %r12, %r8
    jl     3b
    vmovupd %ymm0, (%rdx,%rcx,1)     /* store Dst[i][j .. j+3]                 */
    add    $32, %rcx
    cmp    %r13, %rcx
    jb     5b
7:
    mov    %r13, %rax
    shr    $3, %rax                  /* j = full                               */
    cmp    %r11, %rax
    jae    8f                        /* no remainder columns                   */
6:                                   /* --- scalar tail columns ---            */
    vxorpd %xmm0, %xmm0, %xmm0       /* acc = 0                                */
    xor    %r8d, %r8d                /* k = 0                                  */
    mov    %r15, %r9                 /* r9 = Rhs row pointer for k             */
4:
    movsd  (%rsi,%r8,8), %xmm1       /* Lhs[i][k]                              */
    mulsd  (%r9,%rax,8), %xmm1       /* * Rhs[k][j]                            */
    addsd  %xmm1, %xmm0
    lea    (%r9,%r11,8), %r9         /* next Rhs row                           */
    inc    %r8
    cmp    %r12, %r8
    jl     4b
    movsd  %xmm0, (%rdx,%rax,8)      /* Dst[i][j] = acc                        */
    inc    %rax
    cmp    %r11, %rax
    jb     6b
8:
    lea    (%rsi,%r12,8), %rsi       /* next Lhs row                           */
    lea    (%rdx,%r11,8), %rdx       /* next Dst row                           */
    inc    %rdi
    cmp    %r10, %rdi
    jl     9b
.endm

mm3:
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    sub    $48, %rsp                 /* local spill area                       */

    /* Save values that the kernel-clobbered registers will destroy. */
    mov    %rcx, 0(%rsp)             /* nl                                     */
    mov    %r8,  8(%rsp)             /* nm                                     */
    mov    %rdi, 16(%rsp)            /* ni                                     */
    mov    %rsi, 24(%rsp)            /* nj                                     */
    mov    %r9,  32(%rsp)            /* E                                      */

    /*
     * Stack argument offsets (relative to current rsp):
     *   A = 88, B = 96, F = 104, C = 112, D = 120, G = 128
     */

    /* ---- E = A * B : (ni x nk) * (nk x nj) -> ni x nj ---- */
    mov    %rdi, %r10                /* rows  = ni                             */
    mov    %rsi, %r11                /* cols  = nj                             */
    mov    %rdx, %r12                /* inner = nk                             */
    mov    %r9,  %r13                /* Dst   = E                              */
    mov    88(%rsp), %r14            /* Lhs   = A                              */
    mov    96(%rsp), %r15            /* Rhs   = B                              */
    MKER

    /* ---- F = C * D : (nj x nm) * (nm x nl) -> nj x nl ---- */
    mov    24(%rsp), %r10            /* rows  = nj                             */
    mov    0(%rsp),  %r11            /* cols  = nl                             */
    mov    8(%rsp),  %r12            /* inner = nm                             */
    mov    104(%rsp), %r13           /* Dst   = F                              */
    mov    112(%rsp), %r14           /* Lhs   = C                              */
    mov    120(%rsp), %r15           /* Rhs   = D                              */
    MKER

    /* ---- G = E * F : (ni x nj) * (nj x nl) -> ni x nl ---- */
    mov    16(%rsp), %r10            /* rows  = ni                             */
    mov    0(%rsp),  %r11            /* cols  = nl                             */
    mov    24(%rsp), %r12            /* inner = nj                             */
    mov    128(%rsp), %r13           /* Dst   = G                              */
    mov    32(%rsp),  %r14           /* Lhs   = E                              */
    mov    104(%rsp), %r15           /* Rhs   = F                              */
    MKER

    add    $48, %rsp
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    ret

    .size mm3, .-mm3
