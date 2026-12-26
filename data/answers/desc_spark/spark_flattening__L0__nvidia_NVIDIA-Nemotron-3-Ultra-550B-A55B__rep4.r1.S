.section .rodata
.align 16
.Lconst_0_85:   .double 0.85
.Lconst_0_75:   .double 0.75
.Lconst_0_1:    .double 0.1
.Lconst_0_5:    .double 0.5
.Lconst_0_25:   .double 0.25
.Lconst_1e_99:  .double 1e-99
.Lconst_1_0:    .double 1.0
.Lconst_0_0:    .double 0.0
.Labs_mask:     .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    /* Arguments: rdi = n, rsi = q, rdx = flat */
    movq    %rdi, %rax            /* rax = n */
    testq   %rax, %rax
    jle     .Lend                 /* n <= 0 (should not happen per spec) */

    /* base = q + 168 (since 21 doubles * 8 = 168) */
    leaq    168(%rsi), %r12       /* r12 = base */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r12, %r13            /* base_i = base for i=0 */

.Louter_loop:
    /* m = 1.0 */
    movsd   .Lconst_1_0(%rip), %xmm0

    /* ---- ii = i-1 ---- */
    leaq    -56(%r13), %rbp       /* base_ii = base_i - 56 */
    /* dp = Q(ii+1, PRES) - Q(ii-1, PRES) */
    movsd   88(%rbp), %xmm1
    movsd   -24(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    /* ad = |dp| */
    movsd   %xmm1, %xmm5
    andpd   .Labs_mask(%rip), %xmm5
    /* dp2 = Q(ii+2, PRES) - Q(ii-2, PRES) */
    movsd   144(%rbp), %xmm1
    movsd   -80(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    /* ad2 = |dp2| */
    movsd   %xmm1, %xmm4
    andpd   .Labs_mask(%rip), %xmm4
    /* beta = ad / max(ad2, 1e-99) */
    ucomisd .Lconst_1e_99(%rip), %xmm4
    ja      .Lbeta_use_ad2_1
    movsd   .Lconst_1e_99(%rip), %xmm4
.Lbeta_use_ad2_1:
    movsd   %xmm5, %xmm3
    divsd   %xmm4, %xmm3
    /* z = ad / (GAMC * PRES) */
    movsd   40(%rbp), %xmm6
    movsd   32(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    /* f = (0.85 - beta) / 0.1 */
    movsd   .Lconst_0_85(%rip), %xmm1
    subsd   %xmm3, %xmm1
    divsd   .Lconst_0_1(%rip), %xmm1
    /* clamp f to [0, 1] */
    maxsd   .Lconst_0_0(%rip), %xmm1
    minsd   .Lconst_1_0(%rip), %xmm1
    /* if (Q(ii+1, VELX) < Q(ii-1, VELX)) */
    movsd   64(%rbp), %xmm2
    movsd   -48(%rbp), %xmm3
    comisd  %xmm3, %xmm2
    jb      .Lvelx_lt_1
    /* else: f = 1.0 */
    movsd   .Lconst_1_0(%rip), %xmm1
    jmp     .Lupdate_m_1
.Lvelx_lt_1:
    /* fz = (0.75 - z) / 0.5 */
    movsd   .Lconst_0_75(%rip), %xmm2
    subsd   %xmm7, %xmm2
    divsd   .Lconst_0_5(%rip), %xmm2
    /* clamp fz */
    maxsd   .Lconst_0_0(%rip), %xmm2
    minsd   .Lconst_1_0(%rip), %xmm2
    /* f = max(f, fz) */
    maxsd   %xmm2, %xmm1
.Lupdate_m_1:
    minsd   %xmm1, %xmm0

    /* ---- ii = i ---- */
    movq    %r13, %rbp            /* base_ii = base_i */
    movsd   88(%rbp), %xmm1
    movsd   -24(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm5
    andpd   .Labs_mask(%rip), %xmm5
    movsd   144(%rbp), %xmm1
    movsd   -80(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm4
    andpd   .Labs_mask(%rip), %xmm4
    ucomisd .Lconst_1e_99(%rip), %xmm4
    ja      .Lbeta_use_ad2_2
    movsd   .Lconst_1e_99(%rip), %xmm4
.Lbeta_use_ad2_2:
    movsd   %xmm5, %xmm3
    divsd   %xmm4, %xmm3
    movsd   40(%rbp), %xmm6
    movsd   32(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lconst_0_85(%rip), %xmm1
    subsd   %xmm3, %xmm1
    divsd   .Lconst_0_1(%rip), %xmm1
    maxsd   .Lconst_0_0(%rip), %xmm1
    minsd   .Lconst_1_0(%rip), %xmm1
    movsd   64(%rbp), %xmm2
    movsd   -48(%rbp), %xmm3
    comisd  %xmm3, %xmm2
    jb      .Lvelx_lt_2
    movsd   .Lconst_1_0(%rip), %xmm1
    jmp     .Lupdate_m_2
.Lvelx_lt_2:
    movsd   .Lconst_0_75(%rip), %xmm2
    subsd   %xmm7, %xmm2
    divsd   .Lconst_0_5(%rip), %xmm2
    maxsd   .Lconst_0_0(%rip), %xmm2
    minsd   .Lconst_1_0(%rip), %xmm2
    maxsd   %xmm2, %xmm1
.Lupdate_m_2:
    minsd   %xmm1, %xmm0

    /* ---- ii = i+1 ---- */
    leaq    56(%r13), %rbp        /* base_ii = base_i + 56 */
    movsd   88(%rbp), %xmm1
    movsd   -24(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm5
    andpd   .Labs_mask(%rip), %xmm5
    movsd   144(%rbp), %xmm1
    movsd   -80(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm4
    andpd   .Labs_mask(%rip), %xmm4
    ucomisd .Lconst_1e_99(%rip), %xmm4
    ja      .Lbeta_use_ad2_3
    movsd   .Lconst_1e_99(%rip), %xmm4
.Lbeta_use_ad2_3:
    movsd   %xmm5, %xmm3
    divsd   %xmm4, %xmm3
    movsd   40(%rbp), %xmm6
    movsd   32(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lconst_0_85(%rip), %xmm1
    subsd   %xmm3, %xmm1
    divsd   .Lconst_0_1(%rip), %xmm1
    maxsd   .Lconst_0_0(%rip), %xmm1
    minsd   .Lconst_1_0(%rip), %xmm1
    movsd   64(%rbp), %xmm2
    movsd   -48(%rbp), %xmm3
    comisd  %xmm3, %xmm2
    jb      .Lvelx_lt_3
    movsd   .Lconst_1_0(%rip), %xmm1
    jmp     .Lupdate_m_3
.Lvelx_lt_3:
    movsd   .Lconst_0_75(%rip), %xmm2
    subsd   %xmm7, %xmm2
    divsd   .Lconst_0_5(%rip), %xmm2
    maxsd   .Lconst_0_0(%rip), %xmm2
    minsd   .Lconst_1_0(%rip), %xmm2
    maxsd   %xmm2, %xmm1
.Lupdate_m_3:
    minsd   %xmm1, %xmm0

    /* Store result */
    movsd   %xmm0, (%rdx,%rbx,8)

    /* Next i */
    incq    %rbx
    addq    $56, %r13
    cmpq    %rbx, %rax
    jg      .Louter_loop

.Lend:
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_flattening, .-spark_flattening
