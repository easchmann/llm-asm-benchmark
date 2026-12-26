/* ni_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 * Cell j (j = -2 .. n+1) occupies q[7*(j+2) .. 7*(j+2)+6].
 * Slot byte offset of cell i: 56*(i+2) (= rcx in the loop).
 * Only caller-saved registers are used.
 */
    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    xorpd   %xmm8, %xmm8              /* 0.0 */
    movsd   .Leta(%rip), %xmm13       /* eta = 1e-99 */
    movsd   .Lc085(%rip), %xmm11      /* 0.85 */
    movsd   .Lc075(%rip), %xmm10      /* 0.75 */
    movsd   .Lchalf(%rip), %xmm9      /* 0.5 (= 0.75-0.25, exact) */
    movsd   .Lcone(%rip), %xmm12      /* 1.0 */
    movapd  %xmm11, %xmm14
    subsd   %xmm10, %xmm14            /* 0.85 - 0.75 (same rounding as const fold) */
    movdqa  .Labs(%rip), %xmm15       /* 0x7fff... fabs mask */

    xorl    %eax, %eax                /* byte offset into flat (8*i) */
    movl    $112, %ecx                /* byte offset of cell 0 slot: 56*(0+2) */
    movq    %rdi, %r8
    shlq    $3, %r8                   /* 8*n */

.Lloop:
    /* Delta p = |p[i+1] - p[i-1]| */
    movsd   88(%rsi,%rcx), %xmm0      /* p[i+1] = q[7*(i+3)+4] */
    subsd   -24(%rsi,%rcx), %xmm0     /* p[i-1] = q[7*(i+1)+4] */
    andpd   %xmm15, %xmm0
    /* max(eta, |p[i+2] - p[i-2]|) */
    movsd   144(%rsi,%rcx), %xmm1     /* p[i+2] = q[7*(i+4)+4] */
    subsd   -80(%rsi,%rcx), %xmm1     /* p[i-2] = q[7*i+4] */
    andpd   %xmm15, %xmm1
    maxsd   %xmm13, %xmm1
    /* b = Delta p / max(eta, dp2) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* Z = Delta p / (gamma[i]*p[i]) */
    movsd   40(%rsi,%rcx), %xmm3      /* gamma[i] = q[7*(i+2)+5] */
    mulsd   32(%rsi,%rcx), %xmm3      /* p[i]     = q[7*(i+2)+4] */
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    /* a = max(0, min(1, (0.85 - b)/(0.85-0.75))) */
    movapd  %xmm11, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm14, %xmm5
    minsd   %xmm12, %xmm5
    maxsd   %xmm8, %xmm5
    /* u[i+1] < u[i] ? */
    movsd   64(%rsi,%rcx), %xmm6      /* u[i+1] = q[7*(i+3)+1] */
    ucomisd 8(%rsi,%rcx), %xmm6       /* u[i]   = q[7*(i+2)+1] */
    jae     .Lone
    /* f = max(a, min(1, (0.75 - Z)/(0.75-0.25))) */
    movapd  %xmm10, %xmm7
    subsd   %xmm4, %xmm7
    divsd   %xmm9, %xmm7
    minsd   %xmm12, %xmm7
    maxsd   %xmm5, %xmm7
    jmp     .Lstore
.Lone:
    movapd  %xmm12, %xmm7             /* f = 1 */
.Lstore:
    movsd   %xmm7, (%rdx,%rax)
    addq    $8, %rax
    addq    $56, %rcx
    cmpq    %r8, %rax
    jb      .Lloop
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.Leta:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lchalf:
    .double 0.5
.Lcone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
