.section .rodata
.align 16
const_eta:    .double 1e-99
const_0_85:   .double 0.85
const_0_75:   .double 0.75
const_0_1:    .double 0.1
const_0_5:    .double 0.5
const_1_0:    .double 1.0
const_0_0:    .double 0.0
const_2_0:    .double 2.0
abs_mask:     .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening
.type spark_flattening, @function

/* Macro to compute flattening coefficient f_j for cell j.
 * Input:  %r10 = base address = q + 56*(j+1)  (points to cell j-2)
 * Output: %xmm14 = f_j
 * Clobbers: %xmm8, %xmm9, %xmm10, %xmm14, %xmm15
 * Constants in %xmm0-%xmm7 must be preloaded.
 */
.macro COMPUTE_F
    /* Delta_p = |p_{j+1} - p_{j-1}| */
    movsd   88(%r10), %xmm8          /* p_{j-1} */
    movsd   200(%r10), %xmm9         /* p_{j+1} */
    subsd   %xmm8, %xmm9             /* p_{j+1} - p_{j-1} */
    andpd   abs_mask(%rip), %xmm9    /* |p_{j+1} - p_{j-1}| -> Delta_p in %xmm9 */

    /* denom = |p_{j+2} - p_{j-2}| */
    movsd   32(%r10), %xmm8          /* p_{j-2} */
    movsd   256(%r10), %xmm10        /* p_{j+2} */
    subsd   %xmm8, %xmm10            /* p_{j+2} - p_{j-2} */
    andpd   abs_mask(%rip), %xmm10   /* |p_{j+2} - p_{j-2}| -> denom in %xmm10 */

    /* denom = max(denom, eta) */
    maxsd   %xmm0, %xmm10            /* %xmm0 = eta */

    /* b = Delta_p / denom */
    movsd   %xmm9, %xmm14            /* copy Delta_p */
    divsd   %xmm10, %xmm14           /* b in %xmm14 */

    /* Z = Delta_p / (gamma_j * p_j) */
    movsd   152(%r10), %xmm8         /* gamma_j */
    movsd   144(%r10), %xmm10        /* p_j */
    mulsd   %xmm10, %xmm8            /* gamma_j * p_j in %xmm8 */
    divsd   %xmm8, %xmm9             /* Z in %xmm9 (Delta_p still in %xmm9) */

    /* a = clamp((0.85 - b) / 0.1, 0, 1) */
    movsd   %xmm1, %xmm10            /* 0.85 */
    subsd   %xmm14, %xmm10           /* 0.85 - b */
    divsd   %xmm3, %xmm10            /* /0.1 */
    minsd   %xmm5, %xmm10            /* min with 1.0 */
    maxsd   %xmm6, %xmm10            /* max with 0.0 -> a in %xmm10 */

    /* Load velocities */
    movsd   64(%r10), %xmm8          /* u_{j-1} */
    movsd   176(%r10), %xmm15        /* u_{j+1} */
    ucomisd %xmm8, %xmm15            /* compare u_{j-1} and u_{j+1} -> flags for u_{j+1} - u_{j-1} */
    jb      1f                       /* if u_{j+1} < u_{j-1} jump to compute_tmp */

    /* else f = 1.0 */
    movsd   %xmm5, %xmm14            /* f = 1.0 */
    jmp     2f

1:  /* compute_tmp */
    /* tmp = clamp((0.75 - Z) / 0.5, 0, 1) = clamp((0.75 - Z) * 2, 0, 1) */
    movsd   %xmm2, %xmm14            /* 0.75 */
    subsd   %xmm9, %xmm14            /* 0.75 - Z */
    mulsd   %xmm7, %xmm14            /* *2.0 */
    minsd   %xmm5, %xmm14            /* min with 1.0 */
    maxsd   %xmm6, %xmm14            /* max with 0.0 -> tmp in %xmm14 */
    /* f = max(a, tmp) */
    maxsd   %xmm10, %xmm14           /* f in %xmm14 */

2:
.endm

spark_flattening:
    /* Load constants into %xmm0-%xmm7 */
    movsd   const_eta(%rip),    %xmm0
    movsd   const_0_85(%rip),   %xmm1
    movsd   const_0_75(%rip),   %xmm2
    movsd   const_0_1(%rip),    %xmm3
    movsd   const_0_5(%rip),    %xmm4
    movsd   const_1_0(%rip),    %xmm5
    movsd   const_0_0(%rip),    %xmm6
    movsd   const_2_0(%rip),    %xmm7

    /* Arguments: %rdi = n, %rsi = q, %rdx = flat */
    /* %r10 will hold base address = q + 56*(j+1) */
    mov     %rsi, %r10           /* base for j = -1 */

    /* Compute f for j = -1, 0, 1 and store in %xmm11, %xmm12, %xmm13 */
    COMPUTE_F
    movsd   %xmm14, %xmm11       /* f_{-1} */

    add     $56, %r10            /* advance to j = 0 */
    COMPUTE_F
    movsd   %xmm14, %xmm12       /* f_0 */

    add     $56, %r10            /* advance to j = 1 */
    COMPUTE_F
    movsd   %xmm14, %xmm13       /* f_1 */

    /* Main loop over i = 0 .. n-1 */
    xor     %rcx, %rcx           /* i = 0 */

.Lloop:
    /* flat_i = min(f_{i-1}, f_i, f_{i+1}) */
    movsd   %xmm11, %xmm14
    minsd   %xmm12, %xmm14
    minsd   %xmm13, %xmm14
    movsd   %xmm14, (%rdx, %rcx, 8)   /* store flat[i] */

    inc     %rcx
    cmp     %rdi, %rcx
    jge     .Lend

    /* Compute f_{i+2} (next j) */
    add     $56, %r10
    COMPUTE_F

    /* Shift f registers: f0 = f1; f1 = f2; f2 = f_new */
    movsd   %xmm12, %xmm11
    movsd   %xmm13, %xmm12
    movsd   %xmm14, %xmm13

    jmp     .Lloop

.Lend:
    ret

.size spark_flattening, .-spark_flattening
