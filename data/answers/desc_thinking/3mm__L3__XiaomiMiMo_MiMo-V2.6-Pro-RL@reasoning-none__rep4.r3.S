    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $96, %rsp

    /* Stack layout (offsets relative to %rsp after prologue):
     *   0..95   : locals
     *   96      : saved r15
     *   104     : saved r14
     *   112     : saved r13
     *   120     : saved r12
     *   128     : saved rbp
     *   136     : saved rbx
     *   144     : return address
     *   152     : arg7  E
     *   160     : arg8  A
     *   168     : arg9  B
     *   176     : arg10 F
     *   184     : arg11 C
     *   192     : arg12 D
     *   200     : arg13 G
     *
     * Locals:
     *   0 = ni    8 = nj   16 = nk  24 = nl  32 = nm
     *  40 = E    48 = A   56 = B   64 = F   72 = C  80 = D  88 = G
     */

    movq    %rdi, 0(%rsp)           /* ni */
    movq    %rsi, 8(%rsp)           /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %rcx, 24(%rsp)          /* nl */
    movq    %r8,  32(%rsp)          /* nm */

    movq    152(%rsp), %rax
    movq    %rax, 40(%rsp)          /* E */
    movq    160(%rsp), %rax
    movq    %rax, 48(%rsp)          /* A */
    movq    168(%rsp), %rax
    movq    %rax, 56(%rsp)          /* B */
    movq    176(%rsp), %rax
    movq    %rax, 64(%rsp)          /* F */
    movq    184(%rsp), %rax
    movq    %rax, 72(%rsp)          /* C */
    movq    192(%rsp), %rax
    movq    %rax, 80(%rsp)          /* D */
    movq    200(%rsp), %rax
    movq    %rax, 88(%rsp)          /* G */

    /* =================================================================
     * Part 1: E = A * B      (ni x nk) * (nk x nj) -> ni x nj
     * ================================================================= */
    xorq    %r9, %r9                /* i = 0 */
.L1i:
    movq    0(%rsp), %rax           /* ni */
    cmpq    %r9, %rax
    je      .L1done

    /* r12 = &E[i,0] */
    movq    %r9, %rdi
    movq    8(%rsp), %rsi           /* nj */
    imulq   %rsi, %rdi
    movq    40(%rsp), %r8           /* E */
    leaq    (%r8,%rdi,8), %r12

    /* zero row - use streaming stores that never overshoot */
    xorq    %r13, %r13              /* j = 0 */
    /* jvec: while r13 + 4 <= nj */
.L1z:
    movq    %rsi, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jb      .L1zs
    vxorpd  %ymm9, %ymm9, %ymm9
    vmovupd %ymm9, (%r12,%r13,8)
    addq    $4, %r13
    jmp     .L1z
.L1zs:
    cmpq    %r13, %rsi
    je      .L1zdone
    vxorpd  %xmm9, %xmm9, %xmm9
    vmovsd  %xmm9, (%r12,%r13,8)
    addq    $1, %r13
    jmp     .L1zs
.L1zdone:

    xorq    %r10, %r10              /* k = 0 */
.L1k:
    movq    16(%rsp), %rax          /* nk */
    cmpq    %r10, %rax
    je      .L1iend

    /* rdi = i*nk + k */
    movq    %r9, %rdi
    imulq   %rax, %rdi
    addq    %r10, %rdi
    movq    48(%rsp), %r8           /* A */
    vmovsd  (%r8,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* r13 = &B[k,0] */
    movq    %r10, %rdi
    movq    8(%rsp), %rsi           /* nj */
    imulq   %rsi, %rdi
    movq    56(%rsp), %r8           /* B */
    leaq    (%r8,%rdi,8), %r13

    xorq    %rax, %rax              /* j = 0 */
.L1jv:
    movq    %rsi, %rdi
    subq    %rax, %rdi
    cmpq    $4, %rdi
    jb      .L1jt
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L1jv
.L1jt:
    cmpq    %rax, %rsi
    je      .L1kend
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%r12,%rax,8)
    addq    $1, %rax
    jmp     .L1jt

.L1kend:
    addq    $1, %r10
    jmp     .L1k
.L1iend:
    addq    $1, %r9
    jmp     .L1i
.L1done:

    /* =================================================================
     * Part 2: F = C * D      (nj x nm) * (nm x nl) -> nj x nl
     * ================================================================= */
    xorq    %r9, %r9                /* i = 0 over nj */
.L2i:
    movq    8(%rsp), %rax           /* nj */
    cmpq    %r9, %rax
    je      .L2done

    /* r12 = &F[i,0] */
    movq    %r9, %rdi
    movq    24(%rsp), %rsi          /* nl */
    imulq   %rsi, %rdi
    movq    64(%rsp), %r8           /* F */
    leaq    (%r8,%rdi,8), %r12

    /* zero row */
    xorq    %r13, %r13              /* j = 0 */
.L2z:
    movq    %rsi, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jb      .L2zs
    vxorpd  %ymm9, %ymm9, %ymm9
    vmovupd %ymm9, (%r12,%r13,8)
    addq    $4, %r13
    jmp     .L2z
.L2zs:
    cmpq    %r13, %rsi
    je      .L2zdone
    vxorpd  %xmm9, %xmm9, %xmm9
    vmovsd  %xmm9, (%r12,%r13,8)
    addq    $1, %r13
    jmp     .L2zs
.L2zdone:

    xorq    %r10, %r10              /* k = 0 over nm */
.L2k:
    movq    32(%rsp), %rax          /* nm */
    cmpq    %r10, %rax
    je      .L2iend

    /* rdi = i*nm + k */
    movq    %r9, %rdi
    imulq   %rax, %rdi
    addq    %r10, %rdi
    movq    72(%rsp), %r8           /* C */
    vmovsd  (%r8,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* r13 = &D[k,0] */
    movq    %r10, %rdi
    movq    24(%rsp), %rsi          /* nl */
    imulq   %rsi, %rdi
    movq    80(%rsp), %r8           /* D */
    leaq    (%r8,%rdi,8), %r13

    xorq    %rax, %rax              /* j = 0 */
.L2jv:
    movq    %rsi, %rdi
    subq    %rax, %rdi
    cmpq    $4, %rdi
    jb      .L2jt
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L2jv
.L2jt:
    cmpq    %rax, %rsi
    je      .L2kend
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%r12,%rax,8)
    addq    $1, %rax
    jmp     .L2jt

.L2kend:
    addq    $1, %r10
    jmp     .L2k
.L2iend:
    addq    $1, %r9
    jmp     .L2i
.L2done:

    /* =================================================================
     * Part 3: G = E * F      (ni x nj) * (nj x nl) -> ni x nl
     * ================================================================= */
    xorq    %r9, %r9                /* i = 0 over ni */
.L3i:
    movq    0(%rsp), %rax           /* ni */
    cmpq    %r9, %rax
    je      .L3done

    /* r12 = &G[i,0] */
    movq    %r9, %rdi
    movq    24(%rsp), %rsi          /* nl */
    imulq   %rsi, %rdi
    movq    88(%rsp), %r8           /* G */
    leaq    (%r8,%rdi,8), %r12

    /* zero row */
    xorq    %r13, %r13              /* j = 0 */
.L3z:
    movq    %rsi, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jb      .L3zs
    vxorpd  %ymm9, %ymm9, %ymm9
    vmovupd %ymm9, (%r12,%r13,8)
    addq    $4, %r13
    jmp     .L3z
.L3zs:
    cmpq    %r13, %rsi
    je      .L3zdone
    vxorpd  %xmm9, %xmm9, %xmm9
    vmovsd  %xmm9, (%r12,%r13,8)
    addq    $1, %r13
    jmp     .L3zs
.L3zdone:

    xorq    %r10, %r10              /* k = 0 over nj */
.L3k:
    movq    8(%rsp), %rax           /* nj */
    cmpq    %r10, %rax
    je      .L3iend

    /* rdi = i*nj + k (E is ni x nj) */
    movq    %r9, %rdi
    imulq   %rax, %rdi
    addq    %r10, %rdi
    movq    40(%rsp), %r8           /* E */
    vmovsd  (%r8,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* r13 = &F[k,0] */
    movq    %r10, %rdi
    movq    24(%rsp), %rsi          /* nl */
    imulq   %rsi, %rdi
    movq    64(%rsp), %r8           /* F */
    leaq    (%r8,%rdi,8), %r13

    xorq    %rax, %rax              /* j = 0 */
.L3jv:
    movq    %rsi, %rdi
    subq    %rax, %rdi
    cmpq    $4, %rdi
    jb      .L3jt
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L3jv
.L3jt:
    cmpq    %rax, %rsi
    je      .L3kend
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%r12,%rax,8)
    addq    $1, %rax
    jmp     .L3jt

.L3kend:
    addq    $1, %r10
    jmp     .L3k
.L3iend:
    addq    $1, %r9
    jmp     .L3i
.L3done:

    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm3, .-mm3
