/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * s[j] = 0 for all j
 * for each row i:
 *     q[i]   = sum_j A[i][j] * p[j]
 *     s[j]  += r[i] * A[i][j]
 *
 * Uses AVX (256-bit, unaligned loads/stores), no AVX-512, no FMA,
 * no calls. m, n >= 1 at runtime.
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbx                    /* callee-saved: rbx, r12, r13, r14 */
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* System V args: rdi=m rsi=n rdx=A rcx=s r8=q r9=p 80(%rsp-32)... */
    movq    %rdi, %rbx              /* rbx = m */
    movq    40(%rsp), %r12          /* r12 = r  (8 below entry after 4 pushes) */
    movq    %r9,  %r14              /* r14 = p base (p position restored each row) */
    leaq    (,%rbx,8), %r13         /* r13 = 8*m : row stride in bytes for A and s */

    /* ---- zero s (m doubles) ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %r10              /* s cursor */
    movq    %r13, %r11              /* byte count remaining */
.Lzero_vec:
    cmpq    $32, %r11
    jb      .Lzero_tail
    vmovdqu %ymm0, (%r10)
    addq    $32, %r10
    subq    $32, %r11
    jmp     .Lzero_vec
.Lzero_tail:
    testq   %r11, %r11
    jz      .Lzero_done
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    subq    $8, %r11
    jmp     .Lzero_tail
.Lzero_done:

    /* Loop state:
     *   rdx = current row of A (advances by r13 per row)
     *   rcx = current row of s (advances by r13 per row)
     *   r8  = current q element (advances by 8 per row)
     *   rsi = rows remaining (n)
     *   rax = current row index i (for addressing r[i])          */
    xorl    %eax, %eax
.Lrows:
    movq    %r14, %r9               /* r9 = p cursor, rewound each row */
    movq    %rcx, %r10              /* r10 = s cursor for this row */
    vbroadcastsd (%r12,%rax,8), %ymm2   /* ymm2 = r[i] in all lanes */
    vxorpd  %ymm15, %ymm15, %ymm15     /* vector accumulator for q[i] */
    vxorpd  %xmm6, %xmm6, %xmm6        /* scalar accumulator for q[i] tail */
    movq    %r13, %r11              /* bytes remaining in this row */

    /* 4 doubles per iteration:
     *   qacc += A_row * p_vec
     *   s_vec = s_vec + alpha * A_row ; store                      */
.Lvec:
    cmpq    $32, %r11
    jb      .Ltail
    vmovupd (%rdx), %ymm0            /* a  = A[i][j..j+3] */
    vmovupd (%r9),  %ymm1            /* pvec = p[j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm15, %ymm15    /* qacc += a * pvec */
    vmovupd (%r10), %ymm4            /* svec = s[j..j+3] */
    vmulpd  %ymm2, %ymm0, %ymm5      /* alpha * a */
    vaddpd  %ymm5, %ymm4, %ymm4      /* svec += alpha * a */
    vmovupd %ymm4, (%r10)
    addq    $32, %rdx
    addq    $32, %r9
    addq    $32, %r10
    subq    $32, %r11
    jmp     .Lvec

    /* scalar tail (up to 3 doubles) */
.Ltail:
    testq   %r11, %r11
    jz      .Lstoreq
    vmovsd  (%rdx), %xmm0            /* a = A[i][j] */
    vmovsd  (%r9),  %xmm1            /* p = p[j] */
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6      /* qacc_tail += a * p */
    vmovsd  (%r10), %xmm4            /* s = s[j] */
    vmulsd  %xmm0, %xmm2, %xmm5      /* alpha * a */
    vaddsd  %xmm5, %xmm4, %xmm4      /* s += alpha * a */
    vmovsd  %xmm4, (%r10)
    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %r10
    subq    $8, %r11
    jmp     .Ltail

    /* horizontal reduce of q[i]: lanes of ymm15 plus scalar tail */
.Lstoreq:
    vextractf128 $1, %ymm15, %xmm0   /* xmm0 = [a2, a3] (upper lanes) */
    vaddpd  %xmm0, %xmm15, %xmm0     /* xmm0 = [a0+a2, a1+a3] */
    vaddsd  %xmm6, %xmm0, %xmm0      /* lane0 += scalar tail */
    vmovhlps %xmm0, %xmm0, %xmm1     /* xmm1 = a1+a3 */
    vaddsd  %xmm1, %xmm0, %xmm0      /* total */
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8

    advance:
    addq    %r13, %rdx               /* next row of A */
    addq    %r13, %rcx               /* next row of s */
    incq    %rax                     /* i++ */
    decq    %rsi
    jnz     .Lrows

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
