/*
 * spark_flattening implementation for x86-64 (AVX2)
 * Computes flattening factor for each cell based on pressure and velocity differences.
 */
.section .rodata
.p2align 4
const_abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
const_1e_99:    .double 1e-99, 1e-99
const_0_85:     .double 0.85, 0.85
const_0_1:      .double 0.1, 0.1
const_0_75:     .double 0.75, 0.75
const_0_5:      .double 0.5, 0.5
const_1_0:      .double 1.0, 1.0
const_0_0:      .double 0.0, 0.0

.section .text
.p2align 4
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    /* Arguments:
     *   %rdi = n (long)
     *   %rsi = q (const double*)
     *   %rdx = flat (double*)
     */

    /* Load constants into XMM registers */
    movapd  const_abs_mask(%rip), %xmm9   /* abs mask */
    movapd  const_1e_99(%rip),    %xmm10  /* 1e-99 */
    movapd  const_0_85(%rip),     %xmm11  /* 0.85 */
    movapd  const_0_1(%rip),      %xmm12  /* 0.1 */
    movapd  const_0_75(%rip),     %xmm13  /* 0.75 */
    movapd  const_0_5(%rip),      %xmm14  /* 0.5 */
    movapd  const_1_0(%rip),      %xmm15  /* 1.0 */
    movapd  const_0_0(%rip),      %xmm8   /* 0.0 */

    /* Initialize loop */
    mov     %rdi, %rcx                  /* n -> counter */
    test    %rcx, %rcx
    jz      .Ldone

    lea     168(%rsi), %r8              /* base = q + 21*8 (cell 0 density) */
    mov     %rdx, %r9                   /* flat pointer */

.Louter_loop:
    /* m = 1.0 */
    movapd  %xmm15, %xmm0

    /* ---- offset = -1 (ii = i-1) ---- */
    lea     -56(%r8), %r10              /* cell_ptr for ii = i-1 */
    call    .Lcompute_f                 /* updates %xmm0 = min(%xmm0, f) */

    /* ---- offset = 0 (ii = i) ---- */
    mov     %r8, %r10                   /* cell_ptr for ii = i */
    call    .Lcompute_f

    /* ---- offset = +1 (ii = i+1) ---- */
    lea     56(%r8), %r10               /* cell_ptr for ii = i+1 */
    call    .Lcompute_f

    /* Store result */
    movsd   %xmm0, (%r9)

    /* Next iteration */
    add     $56, %r8                    /* base += 56 (next cell, 7 doubles * 8) */
    add     $8, %r9                     /* flat += 8 */
    dec     %rcx
    jnz     .Louter_loop

.Ldone:
    ret

/* ============================================================
 * Inlined subroutine: compute f for given cell_ptr in %r10,
 * update m in %xmm0 (m = min(m, f))
 * Clobbers: %xmm1-%xmm7, %r10, flags
 * ============================================================ */
.p2align 4
.Lcompute_f:
    /* dp = PRES(ii+1) - PRES(ii-1) */
    movsd   88(%r10), %xmm1             /* PRES(ii+1) */
    movsd   -24(%r10), %xmm2            /* PRES(ii-1) */
    subsd   %xmm2, %xmm1                /* dp */

    /* dp2 = PRES(ii+2) - PRES(ii-2) */
    movsd   144(%r10), %xmm2            /* PRES(ii+2) */
    movsd   -80(%r10), %xmm3            /* PRES(ii-2) */
    subsd   %xmm3, %xmm2                /* dp2 */

    /* ad = |dp|, ad2 = |dp2| */
    movapd  %xmm1, %xmm3
    andpd   %xmm9, %xmm3                /* ad */
    movapd  %xmm2, %xmm4
    andpd   %xmm9, %xmm4                /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    maxsd   %xmm10, %xmm4               /* max(ad2, 1e-99) */
    divsd   %xmm4, %xmm3                /* beta */

    /* z = ad / (GAMC(ii) * PRES(ii)) */
    movsd   40(%r10), %xmm5             /* GAMC(ii) */
    movsd   32(%r10), %xmm6             /* PRES(ii) */
    mulsd   %xmm6, %xmm5                /* GAMC * PRES */
    movapd  %xmm1, %xmm7
    andpd   %xmm9, %xmm7                /* ad = |dp| */
    divsd   %xmm5, %xmm7                /* z */

    /* f = (0.85 - beta) / 0.1 */
    movapd  %xmm11, %xmm5               /* 0.85 */
    subsd   %xmm3, %xmm5                /* 0.85 - beta */
    divsd   %xmm12, %xmm5               /* /0.1 -> f */

    /* clamp f to [0, 1] */
    maxsd   %xmm8, %xmm5                /* max(f, 0) */
    minsd   %xmm15, %xmm5               /* min(f, 1) */

    /* if (VELX(ii+1) < VELX(ii-1)) ... */
    movsd   64(%r10), %xmm6             /* VELX(ii+1) */
    movsd   -48(%r10), %xmm4            /* VELX(ii-1) */
    ucomisd %xmm4, %xmm6                /* compare VELX(ii+1) - VELX(ii-1) */
    jb      .Lvelx_less                 /* jump if VELX(ii+1) < VELX(ii-1) */

    /* else f = 1.0 */
    movapd  %xmm15, %xmm5
    jmp     .Lf_done

.Lvelx_less:
    /* fz = (0.75 - z) / 0.5 */
    movapd  %xmm13, %xmm6               /* 0.75 */
    subsd   %xmm7, %xmm6                /* 0.75 - z */
    divsd   %xmm14, %xmm6               /* /0.5 -> fz */
    maxsd   %xmm8, %xmm6                /* max(fz, 0) */
    minsd   %xmm15, %xmm6               /* min(fz, 1) */
    maxsd   %xmm6, %xmm5                /* f = max(f, fz) */

.Lf_done:
    /* m = min(m, f) */
    minsd   %xmm5, %xmm0
    ret

.size spark_flattening, .-spark_flattening
