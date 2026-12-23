/* ni_flattening - flattening coefficient computation (Quirk-style), scalar SSE2 */

    .text
    .globl  ni_flattening
    .p2align 4
ni_flattening:
    test    %rdi, %rdi              /* n <= 0 : nothing to do */
    jle     .Ldone

    /* Load constants */
    movapd  .Labs(%rip), %xmm8      /* absolute-value mask */
    movsd   .Ltiny(%rip), %xmm9     /* 1e-99 */
    movsd   .Lp85(%rip), %xmm10     /* 0.85 */
    movsd   .Lp10(%rip), %xmm11     /* 0.10 */
    movsd   .Lp75(%rip), %xmm12     /* 0.75 */
    movsd   .Lp50(%rip), %xmm13     /* 0.50 */
    xorpd   %xmm14, %xmm14          /* 0.0 */
    movsd   .Lone(%rip), %xmm15     /* 1.0 */

    xorl    %eax, %eax              /* i = 0 */
    movq    %rsi, %rcx              /* rcx = q + 56*i (base pointer slides) */

.Lloop:
    /* d = |p(i+1) - p(i-1)|, keep signed diff in xmm4 */
    movsd   200(%rcx), %xmm4        /* p_{i+1}   (cell i+1, pressure) */
    subsd   88(%rcx),  %xmm4        /* - p_{i-1} (cell i-1, pressure) */
    movapd  %xmm4, %xmm0
    andpd   %xmm8, %xmm0            /* d */

    /* denom = max(|p(i+2) - p(i-2)|, 1e-99) */
    movsd   256(%rcx), %xmm1        /* p_{i+2} */
    subsd   32(%rcx),  %xmm1        /* - p_{i-2} */
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1            /* >= 1e-99 */
    divsd   %xmm1, %xmm0            /* b = d / denom */

    /* z = d / (gamma_i * p_i) */
    movapd  %xmm4, %xmm3
    andpd   %xmm8, %xmm3            /* d */
    movsd   152(%rcx), %xmm2        /* gamma_i */
    mulsd   144(%rcx), %xmm2        /* gamma_i * p_i (pressure of cell i) */
    divsd   %xmm2, %xmm3            /* z */

    /* A = clamp((0.85 - b) / 0.10, 0, 1) */
    movapd  %xmm10, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm11, %xmm5
    maxsd   %xmm14, %xmm5
    minsd   %xmm15, %xmm5

    /* B = min((0.75 - z) / 0.50, 1) */
    movapd  %xmm12, %xmm6
    subsd   %xmm3, %xmm6
    divsd   %xmm13, %xmm6
    minsd   %xmm15, %xmm6

    /* flat = min(max(A, B), 1) */
    maxsd   %xmm6, %xmm5
    minsd   %xmm15, %xmm5

    /* if ux(i+1) < ux(i) -> use computed value, else 1 */
    movsd   176(%rcx), %xmm7        /* ux_{i+1} */
    comisd  120(%rcx), %xmm7        /* compare with ux_i */
    jae     .Lsmooth
    movsd   %xmm5, (%rdx)
    jmp     .Lnext
.Lsmooth:
    movsd   %xmm15, (%rdx)
.Lnext:
    addq    $56, %rcx               /* advance one cell */
    addq    $8,  %rdx
    incl    %eax
    cmpl    %edi, %eax
    jb      .Lloop
.Ldone:
    ret

    .section .rodata
    .align 16
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lp85:
    .double 0.85
.Lp10:
    .double 0.10
.Lp75:
    .double 0.75
.Lp50:
    .double 0.50
.Lone:
    .double 1.0
