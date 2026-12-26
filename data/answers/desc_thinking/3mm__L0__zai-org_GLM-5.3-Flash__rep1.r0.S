/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes:
 *   E = A * B    (ni x nk) * (nk x nj)
 *   F = C * D    (nj x nm) * (nm x nl)
 *   G = E * F    (ni x nj) * (nj x nl)
 *
 * Strategy: for each output row, zero it, then for each k broadcast
 * M1[i][k] and accumulate a * M2row into the destination row (vectorized
 * over the column index j).  Per output element the products are added
 * in ascending k order with a separate multiply and add (no FMA), matching
 * the scalar reference chain exactly.
 */

    .text
    .globl mm3
    .type   mm3, @function

/*
 * MATMUL macro:
 *   rbx = number of rows of M1 (and dst)
 *   r12 = inner loop count (k)
 *   r13 = number of columns of M2 / dst
 *   r10 = M1 base (row stride = r12 doubles)
 *   r9  = M2 base (row stride = r13 doubles)
 *   r11 = dst base (row stride = r13 doubles)
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9..r15, ymm0..ymm2, ymm7
 */
    .macro MATMUL
    mov    %r13, %r14
    shr    $2, %r14              /* full 4-wide vectors per row */
    mov    %r13, %r15
    and    $3, %r15              /* remainder columns */
    vxorpd %ymm7, %ymm7, %ymm7   /* zero constant */

    .p2align 4
8:  /* ---- outer loop: one destination row per iteration ---- */

    /* zero dst row (r14 full vectors, then r15 scalars) */
    mov    %r11, %rdi
    mov    %r14, %rax
1:  vmovupd %ymm7, (%rdi)
    add    $32, %rdi
    dec    %rax
    jne    1b
    test   %r15, %r15
    je     2f
    mov    %r15, %rax
0:  movq   $0, (%rdi)
    add    $8, %rdi
    dec    %rax
    jne    0b
2:
    mov    %r12, %r8             /* k counter */
    mov    %r9,  %rdx            /* current M2 row pointer */

    .p2align 4
3:  /* ---- k loop ---- */
    vbroadcastsd (%r10), %ymm0    /* a = M1[i][k] */
    mov    %r11, %rsi            /* current dst row pointer */
    mov    %r14, %rcx
    test   %rcx, %rcx
    je     5f
4:  /* vector body: dst += a * M2row */
    vmovupd (%rsi), %ymm2
    vmulpd (%rdx), %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add    $32, %rsi
    add    $32, %rdx
    dec    %rcx
    jne    4b
5:
    test   %r15, %r15
    je     7f
    mov    %r15, %rax
6:  /* scalar remainder */
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add    $8, %rsi
    add    $8, %rdx
    dec    %rax
    jne    6b
7:
    add    $8, %r10              /* next element of M1 row */
    dec    %r8
    jne    3b

    lea    (%r11,%r13,8), %r11   /* advance dst to next row */
    dec    %rbx
    jne    8b
    .endm

mm3:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r9                   /* save E pointer (arg 6) */
    push   %rdi                  /* ni */
    push   %rsi                  /* nj */
    push   %rcx                  /* nl */
    push   %r8                   /* nm */

    /* Stack layout relative to %rsp after the pushes:
     *   0(%rsp)  nm    8(%rsp)  nl   16(%rsp) nj   24(%rsp) ni
     *  32(%rsp)  E
     *  88(%rsp)  A   96(%rsp)  B  104(%rsp) F  112(%rsp) C
     * 120(%rsp)  D  128(%rsp)  G
     */

    mov    %rdx, %r12            /* nk */

    /* E = A * B : (ni x nk) * (nk x nj) */
    mov    88(%rsp), %r10        /* A */
    mov    96(%rsp), %r9         /* B */
    mov    32(%rsp), %r11        /* E */
    mov    24(%rsp), %rbx        /* ni */
    mov    16(%rsp), %r13        /* nj */
    MATMUL

    /* F = C * D : (nj x nm) * (nm x nl) */
    mov    112(%rsp), %r10       /* C */
    mov    120(%rsp), %r9        /* D */
    mov    104(%rsp), %r11       /* F */
    mov    16(%rsp), %rbx        /* nj */
    mov    (%rsp),  %r12         /* nm */
    mov    8(%rsp),  %r13        /* nl */
    MATMUL

    /* G = E * F : (ni x nj) * (nj x nl) */
    mov    32(%rsp),  %r10       /* E */
    mov    104(%rsp), %r9        /* F */
    mov    128(%rsp), %r11       /* G */
    mov    24(%rsp),  %rbx       /* ni */
    mov    16(%rsp),  %r12       /* nj */
    mov    8(%rsp),   %r13       /* nl */
    MATMUL

    vzeroupper
    add    $40, %rsp             /* discard saved caller-saved regs */
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
