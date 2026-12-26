/* ni_flattening - computes flattening coefficients for n cells
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell i (for i in [-2, n+1]) occupies 7 consecutive doubles
 * starting at q[7*(i+2)] in order:
 *   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 int.energy
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
const_eta:
    .double 1e-99
const_0_85:
    .double 0.85
const_0_1:
    .double 0.1
const_0_75:
    .double 0.75
const_0_5:
    .double 0.5
const_1:
    .double 1.0
const_0:
    .double 0.0

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    movq    %rdi, %r10          /* r10 = n            */
    movq    %rsi, %r8           /* r8  = q            */
    movq    %rdx, %r9           /* r9  = flat         */
    xorq    %rax, %rax          /* rax = i = 0        */

    /* load constants used throughout the loop */
    movapd  abs_mask(%rip), %xmm15
    movsd   const_eta(%rip), %xmm14
    movsd   const_0_85(%rip), %xmm13
    movsd   const_0_1(%rip), %xmm12
    movsd   const_0_75(%rip), %xmm11
    movsd   const_0_5(%rip), %xmm10
    movsd   const_1(%rip), %xmm9
    movsd   const_0(%rip), %xmm8

.Lloop:
    cmpq    %r10, %rax
    jge     .Ldone

    /* rcx = pointer to the 7 doubles of cell i
     *     = q + 56*i + 112   (56 = 7*8, 112 = 56*2)
     */
    movq    %rax, %rcx
    imulq   $56, %rcx
    addq    %r8, %rcx
    addq    $112, %rcx

    /* dp = |p_{i+1} - p_{i-1}| */
    movsd   88(%rcx), %xmm0      /* p_{i+1} */
    subsd   -24(%rcx), %xmm0     /* - p_{i-1} */
    andpd   %xmm15, %xmm0        /* xmm0 = dp */

    /* dp2 = |p_{i+2} - p_{i-2}| */
    movsd   144(%rcx), %xmm1     /* p_{i+2} */
    subsd   -80(%rcx), %xmm1     /* - p_{i-2} */
    andpd   %xmm15, %xmm1        /* xmm1 = dp2 */

    /* denom = max(eta, dp2) */
    maxsd   %xmm14, %xmm1        /* xmm1 = denom */

    /* b = dp / denom */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2         /* xmm2 = b */

    /* Z = dp / (gamma_i * p_i) */
    movsd   40(%rcx), %xmm3      /* gamma_i */
    mulsd   32(%rcx), %xmm3      /* * p_i   */
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4         /* xmm4 = Z */

    /* a = clamp01( (0.85 - b) / 0.1 ) */
    movapd  %xmm13, %xmm5        /* 0.85 */
    subsd   %xmm2, %xmm5         /* 0.85 - b */
    divsd   %xmm12, %xmm5        /* / 0.1 */
    minsd   %xmm9, %xmm5         /* min(.,1) */
    maxsd   %xmm8, %xmm5         /* max(.,0) -> xmm5 = a */

    /* f2 = clamp01( (0.75 - Z) / 0.5 ) */
    movapd  %xmm11, %xmm6        /* 0.75 */
    subsd   %xmm4, %xmm6         /* 0.75 - Z */
    divsd   %xmm10, %xmm6        /* / 0.5 */
    minsd   %xmm9, %xmm6         /* min(.,1) */
    maxsd   %xmm8, %xmm6         /* max(.,0) -> xmm6 = f2 */

    /* compare u_{i+1} < u_i */
    movsd   64(%rcx), %xmm7      /* u_{i+1} */
    movsd   8(%rcx), %xmm0       /* u_i      */
    comisd  %xmm0, %xmm7         /* flags: xmm7 vs xmm0 */
    jb      .Lcombine            /* CF=1 => u_{i+1} < u_i */

    /* else branch: f = 1.0 */
    movsd   %xmm9, %xmm5
    jmp     .Lstore

.Lcombine:
    /* f = max(a, f2) */
    maxsd   %xmm6, %xmm5

.Lstore:
    movsd   %xmm5, (%r9,%rax,8)

    incq    %rax
    jmp     .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
