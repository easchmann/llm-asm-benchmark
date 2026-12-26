.section .rodata
.align 16
const_1e_99: .double 1e-99
const_0_85:  .double 0.85
const_0_10:  .double 0.10
const_0_75:  .double 0.75
const_0_50:  .double 0.50
const_1_0:   .double 1.0
const_0_0:   .double 0.0
abs_mask:    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* Save callee-saved XMM registers (xmm8-xmm15) */
    subq    $128, %rsp
    movups  %xmm8,  0(%rsp)
    movups  %xmm9,  16(%rsp)
    movups  %xmm10, 32(%rsp)
    movups  %xmm11, 48(%rsp)
    movups  %xmm12, 64(%rsp)
    movups  %xmm13, 80(%rsp)
    movups  %xmm14, 96(%rsp)
    movups  %xmm15, 112(%rsp)

    /* Arguments: rdi = n, rsi = q, rdx = flat */
    movq    %rdi, %r9          /* r9 = n */
    movq    %rsi, %r10         /* r10 = q */
    movq    %rdx, %r11         /* r11 = flat */
    xorq    %r8, %r8           /* i = 0 */

    /* Load constants into XMM registers */
    movsd   const_1e_99(%rip), %xmm12   /* 1e-99 */
    movsd   const_0_85(%rip),  %xmm13   /* 0.85 */
    movsd   const_0_10(%rip),  %xmm14   /* 0.10 */
    movsd   const_0_75(%rip),  %xmm15   /* 0.75 */
    movsd   const_0_50(%rip),  %xmm10   /* 0.50 */
    movsd   const_1_0(%rip),   %xmm11   /* 1.0 */
    movsd   const_0_0(%rip),   %xmm9    /* 0.0 */
    movupd  abs_mask(%rip),    %xmm8    /* sign-bit mask for absolute value (unaligned load) */

.Loop:
    cmpq    %r8, %r9
    jge     .Lend

    /* Compute byte offset for base_i = 56*i (7 doubles * 8 bytes) */
    imulq   $56, %r8, %rcx     /* rcx = i * 56 */

    /* Load required values from q (base = r10 + rcx) */
    /* Offsets in bytes for cell (i+k) pressure (v=4): 56*(i+k) + 32 */
    movsd   32(%r10,%rcx),  %xmm0   /* p[i-2] */
    movsd   88(%r10,%rcx),  %xmm1   /* p[i-1] */
    movsd   144(%r10,%rcx), %xmm2   /* p[i] */
    movsd   200(%r10,%rcx), %xmm3   /* p[i+1] */
    movsd   256(%r10,%rcx), %xmm4   /* p[i+2] */
    /* gamma[i] (v=5) at 56*(i+2)+40 = 56*i + 152 */
    movsd   152(%r10,%rcx), %xmm5   /* gamma[i] */
    /* u[i] (v=1) at 56*(i+2)+8 = 56*i + 120 */
    movsd   120(%r10,%rcx), %xmm6   /* u[i] */
    /* u[i+1] (v=1) at 56*(i+3)+8 = 56*i + 176 */
    movsd   176(%r10,%rcx), %xmm7   /* u[i+1] */

    /* d2 = |p[i+2] - p[i-2]| */
    subsd   %xmm0, %xmm4            /* xmm4 = p[i+2] - p[i-2] */
    andpd   %xmm8, %xmm4            /* xmm4 = |d2| */

    /* d1 = |p[i+1] - p[i-1]| */
    subsd   %xmm1, %xmm3            /* xmm3 = p[i+1] - p[i-1] */
    andpd   %xmm8, %xmm3            /* xmm3 = |d1| */

    /* Save d1 for later use in z */
    movapd  %xmm3, %xmm0            /* xmm0 = d1 */

    /* z = d1 / (gamma[i] * p[i]) */
    mulsd   %xmm2, %xmm5            /* xmm5 = gamma[i] * p[i] */
    divsd   %xmm5, %xmm3            /* xmm3 = z */

    /* b = d1 / max(d2, 1e-99) */
    maxsd   %xmm12, %xmm4           /* xmm4 = max(d2, 1e-99) */
    divsd   %xmm4, %xmm0            /* xmm0 = b */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movapd  %xmm13, %xmm1           /* xmm1 = 0.85 */
    subsd   %xmm0, %xmm1            /* xmm1 = 0.85 - b */
    divsd   %xmm14, %xmm1           /* xmm1 = (0.85 - b) / 0.10 */
    maxsd   %xmm9, %xmm1            /* xmm1 = max(0, ...) */
    minsd   %xmm11, %xmm1           /* xmm1 = min(1, ...) -> a */

    /* f = 1.0 */
    movapd  %xmm11, %xmm2           /* xmm2 = f = 1.0 */

    /* if (u[i+1] < u[i]) { ... } */
    ucomisd %xmm6, %xmm7            /* compare u[i+1] (xmm7) with u[i] (xmm6) */
    jb      .Lbranch                /* jump if u[i+1] < u[i] */

    /* else: f stays 1.0, jump to store */
    jmp     .Lstore

.Lbranch:
    /* tmp2 = (0.75 - z) / 0.50 */
    movapd  %xmm15, %xmm4           /* xmm4 = 0.75 */
    subsd   %xmm3, %xmm4            /* xmm4 = 0.75 - z */
    divsd   %xmm10, %xmm4           /* xmm4 = (0.75 - z) / 0.50 */

    /* f = max(a, min(1, tmp2)) */
    maxsd   %xmm1, %xmm4            /* xmm4 = max(a, tmp2) */
    minsd   %xmm11, %xmm4           /* xmm4 = min(1, xmm4) */
    movapd  %xmm4, %xmm2            /* f = xmm4 */

.Lstore:
    /* flat[i] = min(1, f)  (f already <= 1, but clamp for safety) */
    minsd   %xmm11, %xmm2
    movsd   %xmm2, (%r11,%r8,8)     /* store flat[i] */

    incq    %r8
    jmp     .Loop

.Lend:
    /* Restore callee-saved XMM registers */
    movups  0(%rsp),  %xmm8
    movups  16(%rsp), %xmm9
    movups  32(%rsp), %xmm10
    movups  48(%rsp), %xmm11
    movups  64(%rsp), %xmm12
    movups  80(%rsp), %xmm13
    movups  96(%rsp), %xmm14
    movups  112(%rsp), %xmm15
    addq    $128, %rsp
    ret

.size ni_flattening, .-ni_flattening
