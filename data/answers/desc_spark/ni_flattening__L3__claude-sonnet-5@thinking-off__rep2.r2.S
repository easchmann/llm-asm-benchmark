/* ni_flattening: x86-64 AT&T syntax, SysV ABI
 * void ni_flattening(long n, const double *q, double *flat)
 * rdi = n, rsi = q, rdx = flat
 */
    .text
    .globl ni_flattening
    .type ni_flattening,@function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r13

    xorq    %rcx, %rcx            /* i = 0 */

.Lloop:
    /* cell index in array = i+2, each cell is 7 doubles */
    leaq    2(%rcx), %rax
    imulq   $7, %rax, %rax        /* rax = 7*(i+2) -> base offset of cell i */
    leaq    (%rsi,%rax,8), %r8    /* r8 = &q[7*(i+2)]  = cell i base */

    /* pointers to cell i-2, i-1, i, i+1, i+2 */
    movq    %r8, %r9
    subq    $56, %r9              /* cell i-2 base (7*8=56 bytes back) */
    movq    %r8, %r10
    subq    $28, %r10             /* cell i-1 base */
    movq    %r8, %r11
    addq    $28, %r11             /* cell i+1 base */
    movq    %r8, %r13
    addq    $56, %r13             /* cell i+2 base */

    /* pressure offset = 4*8 = 32 bytes; gamma offset = 5*8=40; xvel offset = 1*8=8 */
    movsd   32(%r11), %xmm0       /* p[i+1] */
    movsd   32(%r10), %xmm1       /* p[i-1] */
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2
    andpd   .Lc_absmask(%rip), %xmm2  /* d = |p[i+1]-p[i-1]| */

    movsd   32(%r13), %xmm3       /* p[i+2] */
    movsd   32(%r9), %xmm4        /* p[i-2] */
    subsd   %xmm4, %xmm3
    andpd   .Lc_absmask(%rip), %xmm3  /* |p[i+2]-p[i-2]| */

    movsd   .Lc_1e_99(%rip), %xmm12
    maxsd   %xmm12, %xmm3         /* max(denom, 1e-99) */

    movsd   %xmm2, %xmm5
    divsd   %xmm3, %xmm5          /* b = d / denom */

    movsd   32(%r8), %xmm6        /* p[i] */
    movsd   40(%r8), %xmm7        /* gamma[i] */
    mulsd   %xmm7, %xmm6          /* gamma*p[i] */
    movsd   %xmm2, %xmm0
    divsd   %xmm6, %xmm0          /* z = d / (gamma*p[i]) */

    /* compute term1 = clamp((0.85-b)/0.10, 0, 1) */
    movsd   .Lc_0_85(%rip), %xmm8
    movsd   %xmm8, %xmm1          /* 0.85 */
    subsd   %xmm5, %xmm1          /* 0.85 - b */
    movsd   .Lc_0_10(%rip), %xmm9
    divsd   %xmm9, %xmm1          /* /0.10 */
    movsd   .Lc_0_0(%rip), %xmm13
    maxsd   %xmm13, %xmm1         /* max(.,0) */
    movsd   .Lc_1_0(%rip), %xmm14
    minsd   %xmm14, %xmm1         /* min(.,1) */

    /* compute term2 = min((0.75-z)/0.50, 1)  -- capped at 1 only (per spec) */
    movsd   .Lc_0_75(%rip), %xmm10
    movsd   %xmm10, %xmm2         /* 0.75 */
    subsd   %xmm0, %xmm2          /* 0.75 - z */
    movsd   .Lc_0_50(%rip), %xmm11
    divsd   %xmm11, %xmm2         /* /0.50 */
    minsd   %xmm14, %xmm2         /* min(.,1) */

    /* result = max(term1, term2), then min with 1 */
    maxsd   %xmm2, %xmm1
    minsd   %xmm14, %xmm1

    /* check xvel[i+1] < xvel[i] : if true use computed flat, else flat = 1 */
    movsd   8(%r8), %xmm4         /* xvel[i] */
    movsd   8(%r11), %xmm3        /* xvel[i+1] */
    comisd  %xmm3, %xmm4          /* compare xvel[i] (dst) with xvel[i+1] (src): sets flags for xvel[i] vs xvel[i+1] */
    jbe     .Lelse                /* if xvel[i] <= xvel[i+1] -> NOT(xvel[i+1]<xvel[i]) -> flat = 1 */

    movsd   %xmm1, (%rdx,%rcx,8)
    jmp     .Lnext

.Lelse:
    movsd   %xmm14, (%rdx,%rcx,8)

.Lnext:
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    popq    %r13

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Lc_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lc_0_85: .double 0.85
.Lc_0_10: .double 0.10
.Lc_0_75: .double 0.75
.Lc_0_50: .double 0.50
.Lc_1e_99: .double 1e-99
.Lc_0_0:  .double 0.0
.Lc_1_0:  .double 1.0
