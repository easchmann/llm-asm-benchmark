/* spark_flattening.s - AVX2 implementation */
.section .rodata
.align 32
/* Floating-point constants */
c_1:            .double 1.0
c_0:            .double 0.0
c_0_1:          .double 0.1
c_0_5:          .double 0.5
c_0_85:         .double 0.85
c_0_75:         .double 0.75
c_0_25:         .double 0.25
c_1e_99:        .double 1e-99

/* Integer constants for index calculations (32-bit) */
c_7:            .long 7,7,7,7
c_25:           .long 25,25,25,25   /* 7*3 + 4 (PRES) */
c_22:           .long 22,22,22,22   /* 7*3 + 1 (VELX) */
c_26:           .long 26,26,26,26   /* 7*3 + 5 (GAMC) */
c_inc:          .long 0,1,2,3
c_neg3:         .long -3,-3,-3,-3
c_neg2:         .long -2,-2,-2,-2
c_neg1:         .long -1,-1,-1,-1
c_0i:           .long 0,0,0,0
c_1i:           .long 1,1,1,1
c_2i:           .long 2,2,2,2
c_3i:           .long 3,3,3,3

/* Sign mask for absolute value (clear sign bit) */
c_sign_mask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
                .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = q (const double *)
     *   rdx = flat (double *)
     */
    pushq   %rbp
    movq    %rsp, %rbp

    /* Check if n < 4 -> scalar loop */
    cmpq    $3, %rdi
    jbe     .Lscalar_loop

    /* Vector loop setup */
    movq    %rdi, %r8          /* r8 = n */
    shrq    $2, %r8            /* r8 = n_vec = n / 4 */
    xorq    %r9, %r9           /* r9 = i0 = 0 */

    /* Preload constant 7 into xmm8 (keep for index scaling) */
    vmovdqa c_7(%rip), %xmm8

    /* Initialize all-ones mask for gathers in ymm15 (permanent) */
    vpcmpeqd %ymm15, %ymm15, %ymm15   /* ymm15 = all 1s */

    /* Main vector loop */
.align 16
.Lvector_loop:
    /* --- Generate base_i = [i0, i0+1, i0+2, i0+3] in xmm0 --- */
    vmovdqa c_inc(%rip), %xmm0
    vpbroadcastd %r9d, %xmm1
    vpaddd %xmm1, %xmm0, %xmm0        /* xmm0 = base_i */

    /* --- Load pressures for cells c_m2, c_m1, c_0, c_p1, c_p2 into ymm0-ymm4 --- */
    vmovdqa c_25(%rip), %xmm9     /* xmm9 = 25 (pres offset) */

    /* c_m2 = base_i - 2 */
    vmovdqa c_neg2(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm0    /* ymm0 = pres_m2 */

    /* c_m1 = base_i - 1 */
    vmovdqa c_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm1    /* ymm1 = pres_m1 */

    /* c_0 = base_i */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm2    /* ymm2 = pres_0 */

    /* c_p1 = base_i + 1 */
    vmovdqa c_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm3    /* ymm3 = pres_p1 */

    /* c_p2 = base_i + 2 */
    vmovdqa c_2i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm4    /* ymm4 = pres_p2 */

    /* --- Load velocities for cells c_m2, c_m1, c_0, c_p1, c_p2 into ymm5-ymm9 --- */
    vmovdqa c_22(%rip), %xmm9     /* xmm9 = 22 (velx offset) */

    /* c_m2 */
    vmovdqa c_neg2(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm5    /* ymm5 = velx_m2 */

    /* c_m1 */
    vmovdqa c_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm6    /* ymm6 = velx_m1 */

    /* c_0 */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm7    /* ymm7 = velx_0 */

    /* c_p1 */
    vmovdqa c_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm8    /* ymm8 = velx_p1 */

    /* c_p2 */
    vmovdqa c_2i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm9    /* ymm9 = velx_p2 */

    /* --- Load gamc for cells c_m1, c_0, c_p1 into ymm10-ymm12 --- */
    vmovdqa c_26(%rip), %xmm9     /* xmm9 = 26 (gamc offset) */

    /* c_m1 */
    vmovdqa c_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm10   /* ymm10 = gamc_m1 */

    /* c_0 */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm11   /* ymm11 = gamc_0 */

    /* c_p1 */
    vmovdqa c_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm12   /* ymm12 = gamc_p1 */

    /* --- Initialize m = 1.0 in ymm13 --- */
    vbroadcastsd c_1(%rip), %ymm13

    /* ================================================================
     * ii = i-1 (uses c_m1)
     * dp = pres_0 - pres_m2
     * dp2 = pres_p1 - pres_m3  (gather pres_m3 on the fly)
     * ================================================================ */
    /* dp = ymm2 - ymm0 -> ymm14 */
    vsubpd %ymm0, %ymm2, %ymm14

    /* Gather pres_m3 (c_m3 = base_i - 3) into ymm0 (reuse) */
    vmovdqa c_neg3(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vmovdqa c_25(%rip), %xmm9
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm0    /* ymm0 = pres_m3 */

    /* dp2 = pres_p1 - pres_m3 = ymm3 - ymm0 -> ymm15 (temp) */
    vsubpd %ymm0, %ymm3, %ymm0    /* ymm0 = dp2 */

    /* ad = |dp|, ad2 = |dp2| */
    vmovdqa c_sign_mask(%rip), %ymm1
    vandpd %ymm1, %ymm14, %ymm14   /* ad */
    vandpd %ymm1, %ymm0, %ymm0     /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    vbroadcastsd c_1e_99(%rip), %ymm1
    vmaxpd %ymm1, %ymm0, %ymm0
    vdivpd %ymm0, %ymm14, %ymm14   /* ymm14 = beta */

    /* z = ad / (gamc_m1 * pres_m1) */
    vmulpd %ymm1, %ymm10, %ymm0    /* gamc_m1 * pres_m1 */
    vdivpd %ymm0, %ymm14, %ymm0    /* ymm0 = z */

    /* f = (0.85 - beta) / 0.1 */
    vbroadcastsd c_0_85(%rip), %ymm1
    vsubpd %ymm14, %ymm1, %ymm14
    vbroadcastsd c_0_1(%rip), %ymm1
    vdivpd %ymm1, %ymm14, %ymm14    /* ymm14 = f */

    /* clamp f to [0, 1] */
    vbroadcastsd c_0(%rip), %ymm1
    vmaxpd %ymm1, %ymm14, %ymm14
    vbroadcastsd c_1(%rip), %ymm1
    vminpd %ymm1, %ymm14, %ymm14    /* ymm14 = f clamped */

    /* Condition: velx_0 < velx_m2 ? (ymm7 < ymm5) */
    vcmppd $1, %ymm5, %ymm7, %ymm1  /* ymm1 = mask (lt) */

    /* Compute fz = (0.75 - z) / 0.5, clamp to [0,1] */
    vbroadcastsd c_0_75(%rip), %ymm2
    vsubpd %ymm0, %ymm2, %ymm2      /* 0.75 - z */
    vbroadcastsd c_0_5(%rip), %ymm3
    vdivpd %ymm3, %ymm2, %ymm2      /* fz */
    vbroadcastsd c_0(%rip), %ymm3
    vmaxpd %ymm3, %ymm2, %ymm2
    vbroadcastsd c_1(%rip), %ymm3
    vminpd %ymm3, %ymm2, %ymm2      /* ymm2 = fz clamped */

    /* f_true = max(f, fz) */
    vmaxpd %ymm14, %ymm2, %ymm2     /* ymm2 = f_true */

    /* f_false = 1.0 */
    vbroadcastsd c_1(%rip), %ymm3   /* ymm3 = 1.0 */

    /* Blend: f = mask ? f_true : f_false using bitwise ops */
    vandpd %ymm1, %ymm2, %ymm2      /* mask & f_true */
    vandnpd %ymm1, %ymm3, %ymm3     /* ~mask & 1.0 */
    vorpd %ymm2, %ymm3, %ymm14      /* ymm14 = f */

    /* m = min(m, f) */
    vminpd %ymm14, %ymm13, %ymm13

    /* ================================================================
     * ii = i (uses c_0)
     * dp = pres_p1 - pres_m1
     * dp2 = pres_p2 - pres_m2
     * ================================================================ */
    /* dp = ymm3 - ymm1 -> ymm14 */
    vsubpd %ymm1, %ymm3, %ymm14
    /* dp2 = ymm4 - ymm0 (ymm0 is pres_m2 from earlier? No, ymm0 was overwritten with dp2 then z. 
       But we still have pres_m2 in... wait, we overwrote ymm0 with pres_m3 then dp2 then z.
       We need pres_m2 again. But we have it in... we lost it.
       Let's recompute: pres_m2 is Q(i-2, PRES). We have base_i, we can gather again or save earlier.
       Better: keep pres_m2 in a register. We have ymm0-ymm4 for pres_m2..pres_p2.
       In first block, we used ymm0 for pres_m2, then overwrote with pres_m3.
       We need pres_m2 for dp2 in second block (pres_p2 - pres_m2).
       So we must preserve pres_m2. Let's use ymm0 for pres_m2 throughout.
       In first block, we needed pres_m3. We can gather pres_m3 into a temporary (e.g., ymm1).
       But ymm1 holds pres_m1. We have ymm5-ymm12 for vel/gamc.
       We have ymm14 for dp, ymm13 for m.
       Available: ymm0-ymm4 for pressures. We used ymm0=pres_m2, ymm1=pres_m1, ymm2=pres_0, ymm3=pres_p1, ymm4=pres_p2.
       For first block, we need pres_m3. We can gather into ymm1 (overwriting pres_m1) but we need pres_m1 later for z and for third block dp2.
       Actually, for first block z we need pres_m1 (ymm1) and gamc_m1 (ymm10). So we must keep ymm1.
       For third block dp2 we need pres_m1 (ymm1) and pres_p3.
       So we cannot overwrite ymm1.
       We have ymm15 as mask (permanent). ymm14, ymm13 used.
       We can use ymm0 for pres_m2, but we overwrote it with pres_m3.
       Solution: gather pres_m3 into a register we can spare, like ymm1? No.
       Let's gather pres_m3 into ymm0 (overwriting pres_m2), compute dp2, then we don't need pres_m3 anymore.
       But for second block we need pres_m2 again. So we must reload pres_m2 or keep it.
       Since we have the indices, we can gather pres_m2 again in second block. It's only one gather.
       Or we can keep pres_m2 in ymm0 and gather pres_m3 into ymm1, but then we lose pres_m1.
       We need pres_m1 for first block z and third block dp2.
       We have 16 ymm registers. Let's list usage:
       ymm0: pres_m2 (initially), then pres_m3, then dp2, then z
       ymm1: pres_m1
       ymm2: pres_0
       ymm3: pres_p1
       ymm4: pres_p2
       ymm5: velx_m2
       ymm6: velx_m1
       ymm7: velx_0
       ymm8: velx_p1
       ymm9: velx_p2
       ymm10: gamc_m1
       ymm11: gamc_0
       ymm12: gamc_p1
       ymm13: m
       ymm14: dp, ad, beta, f
       ymm15: mask (all-ones)
       We have no free ymm register for pres_m3 without overwriting something needed later.
       But pres_m3 is only used in first block for dp2. After first block, we don't need it.
       pres_m2 is used in first block for dp, and in second block for dp2.
       So we need to preserve pres_m2 across first block.
       We can move pres_m2 to another register before overwriting ymm0.
       Which register? ymm1 is needed, ymm2,3,4 needed. ymm5-12 needed. ymm13,14,15 needed.
       We could spill to stack, but that's slow.
       Better: recompute pres_m2 in second block by gathering again. It's one gatherdpd.
       Or, we can keep pres_m2 in ymm0, and for pres_m3 gather into ymm1, but save pres_m1 first? No space.
       Actually, we have xmm registers for index calculation, but ymm are all used.
       Let's change strategy: in first block, compute dp = pres_0 - pres_m2 (ymm2 - ymm0 -> ymm14).
       Then for dp2 = pres_p1 - pres_m3, gather pres_m3 into ymm0 (overwriting pres_m2), compute dp2 = ymm3 - ymm0 -> ymm0.
       Then after first block, we need pres_m2 again for second block. We can gather pres_m2 again at start of second block.
       Since we have base_i in xmm0, we can gather pres_m2 (c_m2) again. That's fine.
       Similarly, for third block we need pres_p3, gather on the fly.
       So we don't need to preserve pres_m2 across first block. We'll re-gather in second block.
       But wait, in the current code, after first block, ymm0 holds z. ymm1 holds pres_m1. ymm2 pres_0, ymm3 pres_p1, ymm4 pres_p2.
       For second block, we need pres_m2 and pres_m1 and pres_p1 and pres_p2.
       We have pres_m1 (ymm1), pres_0 (ymm2), pres_p1 (ymm3), pres_p2 (ymm4). We need pres_m2.
       So at start of second block, gather pres_m2 into ymm0.
       Then dp = ymm3 - ymm1 (pres_p1 - pres_m1) -> ymm14.
       dp2 = ymm4 - ymm0 (pres_p2 - pres_m2) -> ymm0.
       This works.
       Similarly, third block needs pres_p3, gather into ymm0 (or ymm1).
       Let's adjust the code accordingly.

       I'll rewrite the three blocks with this register management.
