.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    movq    %rdi, %rcx            /* rcx = loop counter (n) */
    movq    %rdx, %rdi            /* rdi = flat pointer (output) */
    /* rsi = q (base pointer for cell -2, will increment by 56 each iteration) */

    testq   %rcx, %rcx
    jz      .Ldone

.Lloop:
    /* Load primitive values for cell i (base pointer in rsi) */
    /* Offsets in bytes from base_i = q + 56*i (since rsi starts at q) */
    movsd   32(%rsi), %xmm0       /* p[i-2] */
    movsd   88(%rsi), %xmm1       /* p[i-1] */
    movsd   144(%rsi), %xmm2      /* p[i] */
    movsd   200(%rsi), %xmm3      /* p[i+1] */
    movsd   256(%rsi), %xmm4      /* p[i+2] */
    movsd   120(%rsi), %xmm5      /* u[i] */
    movsd   176(%rsi), %xmm6      /* u[i+1] */
    movsd   152(%rsi), %xmm7      /* gamma[i] */

    /* d1 = |p[i+1] - p[i-1]| */
    subsd   %xmm1, %xmm3          /* xmm3 = p[i+1] - p[i-1] */
    andpd   .Labs_mask(%rip), %xmm3   /* xmm3 = d1 (absolute value) */

    /* d2 = |p[i+2] - p[i-2]| */
    subsd   %xmm0, %xmm4          /* xmm4 = p[i+2] - p[i-2] */
    andpd   .Labs_mask(%rip), %xmm4   /* xmm4 = d2 */

    /* Save d1 for later z computation */
    movsd   %xmm3, %xmm0          /* xmm0 = d1 */

    /* b = d1 / max(d2, 1e-99) */
    maxsd   .Lconst_1e_99(%rip), %xmm4   /* xmm4 = max(d2, 1e-99) */
    divsd   %xmm4, %xmm3          /* xmm3 = b */

    /* z = d1 / (gamma[i] * p[i]) */
    mulsd   %xmm2, %xmm7          /* xmm7 = gamma[i] * p[i] */
    divsd   %xmm7, %xmm0          /* xmm0 = z */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd   .Lconst_0_85(%rip), %xmm1
    subsd   %xmm3, %xmm1          /* xmm1 = 0.85 - b */
    divsd   .Lconst_0_10(%rip), %xmm1   /* xmm1 = (0.85 - b) / 0.10 */
    minsd   .Lconst_1_0(%rip), %xmm1    /* xmm1 = min(1, ...) */
    maxsd   .Lconst_0_0(%rip), %xmm1    /* xmm1 = a */

    /* f = 1 (default) */
    movsd   .Lconst_1_0(%rip), %xmm4    /* xmm4 = 1.0 */

    /* if u[i+1] < u[i]: f = max(a, min(1, (0.75 - z) / 0.50)) */
    comisd  %xmm5, %xmm6          /* compare u[i+1] (xmm6) and u[i] (xmm5) */
    jae     .Lskip_alt            /* jump if u[i+1] >= u[i] */

    movsd   .Lconst_0_75(%rip), %xmm2
    subsd   %xmm0, %xmm2          /* xmm2 = 0.75 - z */
    divsd   .Lconst_0_50(%rip), %xmm2   /* xmm2 = (0.75 - z) / 0.50 */
    minsd   .Lconst_1_0(%rip), %xmm2    /* xmm2 = min(1, ...) */
    maxsd   %xmm1, %xmm2          /* xmm2 = max(a, ...) = f_alt */
    movsd   %xmm2, %xmm4          /* f = f_alt */

.Lskip_alt:
    /* flat[i] = min(1, f) */
    minsd   .Lconst_1_0(%rip), %xmm4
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
.Labs_mask:    .quad  0x7FFFFFFFFFFFFFFF
               .quad  0xFFFFFFFFFFFFFFFF
