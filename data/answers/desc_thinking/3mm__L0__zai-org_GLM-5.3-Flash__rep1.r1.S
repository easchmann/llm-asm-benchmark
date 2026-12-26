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
 * Strategy (identical for all three products, via the MATMUL macro):
 * For every destination row, zero it, then for each k broadcast
 * M1[i][k] into both lanes of an xmm register and accumulate
 * dst_row += a * M2_row, vectorized 4-wide over the column index,
 * with a scalar tail.  Per column the products are accumulated in
 * ascending k order with a separate multiply and add (no FMA, no
 * reassociation), so each element matches the scalar reference step
 * for step.  Only SSE2 instructions are used, which every x86-64
 * CPU implements.
 */

    .text
    .globl mm3
    .type   mm3, @function

/*
 * MATMUL macro -- register interface (set up by caller):
 *   rbx = number of rows of M1 / dst
 *   r12 = inner loop count (k)
 *   r13 = number of columns of M2 / dst
 *   r10 = M1 base pointer (row i starts walking; stride = r12 doubles)
 *   r9  = M2 base pointer (row stride = r13 doubles)
 *   r11 = dst base pointer (row stride = r13 doubles)
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r14, r15, xmm0-2, xmm7.
 * Preserves: rbx, r9, r10, r11, r12, r13.
 */
    .macro MATMUL
    mov    %r13, %r14
    shr    $2, %r14              /* full 4-column blocks per row */
    mov    %r13, %r15
    and    $3, %r15              /* remainder columns */
    xorpd  %xmm7, %xmm7          /* zero constant */

    .p2align 4
8:  /* ---- outer loop: one destination row per iteration ---- */

    /* zero dst row (r14 blocks of 4, then r15 scalars) */
    mov    %r11, %rdi
    mov    %r14, %rax
1:  movupd %xmm7, (%rdi)
    movupd %xmm7, 16(%rdi)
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
    movsd  (%r10), %xmm0         /* a = M1[i][k] */
    unpcklpd %xmm0, %xmm0        /* broadcast a to both lanes */
    mov    %r11, %rsi            /* current dst row pointer */
    mov    %r14, %rcx
    test   %rcx, %rcx
    je     5f
4:  /* vector body: dst += a * M2row, 4 columns at a time */
    movupd (%rdx), %xmm1
    movupd 16(%rdx), %xmm2
    mulpd  %xmm0, %xmm1
    mulpd  %xmm0, %xmm2
    addpd  (%rsi), %xmm1
    addpd  16(%rsi), %xmm2
    movupd %xmm1, (%rsi)
    movupd %xmm2, 16(%rsi)
    add    $32, %rsi
    add    $32, %rdx
    dec    %rcx
    jne    4b
5:
    test   %r15, %r15
    je     7f
    mov    %r15, %rax
6:  /* scalar remainder columns */
    movsd  (%rdx), %xmm1
    mulsd  %xmm0, %xmm1          /* a * M2[i][j] */
    addsd  (%rsi), %xmm1
    movsd  %xmm1, (%rsi)
    add    $8, %rsi
    add    $8, %rdx
    dec    %rax
    jne    6b
7:
    add    $8, %r10              /* advance along M1 row i */
    dec    %r8
    jne    3b

    lea    (%r11,%r13,8), %r11   /* dst -> next row */
    dec    %rbx
    jne    8b
    .endm

mm3:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $104, %rsp            /* frame now 16-byte aligned */

    /* Frame layout (offsets from %rsp):
     *   0(%rsp)  ni     8(%rsp)  nj    16(%rsp) nk    24(%rsp) nl
     *  32(%rsp)  nm    40(%rsp)  E
     *  48(%rsp)  A    56(%rsp)  B    64(%rsp)  F    72(%rsp)  C
     *  80(%rsp)  D    88(%rsp)  G    96(%rsp)  pad
     */

    mov    %rdi, 0(%rsp)         /* ni */
    mov    %rsi, 8(%rsp)         /* nj */
    mov    %rdx, 16(%rsp)        /* nk */
    mov    %rcx, 24(%rsp)        /* nl */
    mov    %r8,  32(%rsp)        /* nm */
    mov    %r9,  40(%rsp)        /* E  */

    /* Copy the stack-passed pointer arguments into the frame.
     * At entry they sit at rsp_entry+8 (A) .. rsp_entry+48 (G);
     * the prologue consumed 6*8 + 104 = 152 bytes, so add 152. */
    mov    160(%rsp), %rax
    mov    %rax, 48(%rsp)        /* A */
    mov    168(%rsp), %rax
    mov    %rax, 56(%rsp)        /* B */
    mov    176(%rsp), %rax
    mov    %rax, 64(%rsp)        /* F */
    mov    184(%rsp), %rax
    mov    %rax, 72(%rsp)        /* C */
    mov    192(%rsp), %rax
    mov    %rax, 80(%rsp)        /* D */
    mov    200(%rsp), %rax
    mov    %rax, 88(%rsp)        /* G */

    /* E = A * B : (ni x nk) * (nk x nj) */
    mov    %rdi, %rbx            /* ni */
    mov    %rsi, %r13            /* nj */
    mov    %rdx, %r12            /* nk */
    mov    %r9,  %r11            /* E  */
    mov    48(%rsp), %r10        /* A  */
    mov    56(%rsp), %r9         /* B  */
    MATMUL

    /* F = C * D : (nj x nm) * (nm x nl) */
    mov    8(%rsp),  %rbx        /* nj */
    mov    32(%rsp), %r12        /* nm */
    mov    24(%rsp), %r13        /* nl */
    mov    64(%rsp), %r11        /* F  */
    mov    72(%rsp), %r10        /* C  */
    mov    80(%rsp), %r9         /* D  */
    MATMUL

    /* G = E * F : (ni x nj) * (nj x nl) */
    mov    0(%rsp),  %rbx        /* ni */
    mov    8(%rsp),  %r12        /* nj */
    mov    24(%rsp), %r13        /* nl */
    mov    88(%rsp), %r11        /* G  */
    mov    40(%rsp), %r10        /* E  */
    mov    64(%rsp), %r9         /* F  */
    MATMUL

    add    $104, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
