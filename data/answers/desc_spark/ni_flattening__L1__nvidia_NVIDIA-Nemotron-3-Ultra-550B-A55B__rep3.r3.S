.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* System V AMD64 calling convention:
     *   rdi = n (long)
     *   rsi = q (const double *)
     *   rdx = flat (double *)
     */
    movq    %rdi, %rcx            /* rcx = n (loop counter) */
    movq    %rdx, %rdi            /* rdi = flat (output pointer) */
    /* rsi = q (base pointer for cell -2) */

    testq   %rcx, %rcx
    jz      .Ldone

    /* Load constants into XMM registers to avoid RIP-relative memory ops in the loop */
    movsd   .Lconst_1e_99(%rip), %xmm8
    movsd   .Lconst_0_85(%rip),  %xmm9
    movsd   .Lconst_0_10(%rip),  %xmm10
    movsd   .Lconst_0_75(%rip),  %xmm11
    movsd   .Lconst_0_50(%rip),  %xmm12
    movsd   .Lconst_1_0(%rip),   %xmm13
    movsd   .Lconst_0_0(%rip),   %xmm14
    movapd  .Labs_mask(%rip),    %xmm15   /* 128-bit mask for absolute value */

.p2align 4
.Lloop:
    /* Load primitive values for cell i (rsi points to cell i-2) */
    movsd   32(%rsi),  %xmm0      /* p[i-2] */
    movsd   88(%rsi),  %xmm1      /* p[i-1] */
    movsd   144(%rsi), %xmm2      /* p[i]   */
    movsd   200(%rsi), %xmm3      /* p[i+1] */
    movsd   256(%rsi), %xmm4      /* p[i+2] */
    movsd   120(%rsi), %xmm5      /* u[i]   */
    movsd   176(%rsi), %xmm6      /* u[i+1] */
    movsd   152(%rsi), %xmm7      /* gamma[i] */

    /* d1 = |p[i+1] - p[i-1]| */
    subsd   %xmm1, %xmm3          /* xmm3 = p[i+1] - p[i-1] */
    andpd   %xmm15, %xmm3         /* xmm3 = d1 (absolute value) */

    /* d2 = |p[i+2] - p[i-2]| */
    subsd   %xmm0, %xmm4          /* xmm4 = p[i+2] - p[i-2] */
    andpd   %xmm15, %xmm4         /* xmm4 = d2 */

    /* Save d1 for later z computation */
    movapd  %xmm3, %xmm0          /* xmm0 = d1 */

    /* b = d1 / max(d2, 1e-99) */
    maxsd   %xmm8, %xmm4          /* xmm4 = max(d2, 1e-99) */
    divsd   %xmm4, %xmm3          /* xmm3 = b */

    /* z = d1 / (gamma[i] * p[i]) */
    mulsd   %xmm2, %xmm7          /* xmm7 = gamma[i] * p[i] */
    divsd   %xmm7, %xmm0          /* xmm0 = z */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movapd  %xmm9, %xmm1          /* xmm1 = 0.85 */
    subsd   %xmm3, %xmm1          /* xmm1 = 0.85 - b */
    divsd   %xmm10, %xmm1         /* xmm1 = (0.85 - b) / 0.10 */
    minsd   %xmm13, %xmm1         /* xmm1 = min(1, ...) */
    maxsd   %xmm14, %xmm1         /* xmm1 = a */

    /* f = 1 (default) */
    movapd  %xmm13, %xmm4         /* xmm4 = 1.0 */

    /* if u[i+1] < u[i]: f = max(a, min(1, (0.75 - z) / 0.50)) */
    comisd  %xmm5, %xmm6          /* compare u[i+1] (xmm6) and u[i] (xmm5) */
    jae     .Lskip_alt            /* jump if u[i+1] >= u[i] */

    movapd  %xmm11, %xmm2         /* xmm2 = 0.75 */
    subsd   %xmm0, %xmm2          /* xmm2 = 0.75 - z */
    divsd   %xmm12, %xmm2         /* xmm2 = (0.75 - z) / 0.50 */
    minsd   %xmm13, %xmm2         /* xmm2 = min(1, ...) */
    maxsd   %xmm1, %xmm2          /* xmm2 = max(a, ...) = f_alt */
    movapd  %xmm2, %xmm4          /* f = f_alt */

.Lskip_alt:
    /* flat[i] = min(1, f) */
    minsd   %xmm13, %xmm4
    movsd   %xmm4, (%rdi)         /* store result */

    /* Advance to next cell */
    addq    $56, %rsi             /* next base_i (7 doubles * 8 bytes) */
    addq    $8, %rdi              /* next flat element */
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret

.size ni_flattening, .-ni_flattening

.section .rodata
.align 16
.Lconst_1e_99: .double 1e-99
.Lconst_0_85:  .double 0.85
.Lconst_0_10:  .double 0.10
.Lconst_0_75:  .double 0.75
.Lconst_0_50:  .double 0.50
.Lconst_1_0:   .double 1.0
.Lconst_0_0:   .double 0.0
.align 16
.Labs_mask:    .quad  0x7FFFFFFFFFFFFFFF
               .quad  0xFFFFFFFFFFFFFFFF
