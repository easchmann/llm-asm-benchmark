/* spark_flattening.s - AVX2 implementation */
.section .rodata
.align 32

/* Integer constants for index calculations */
c_7:            .long 7,7,7,7
c_25:           .long 25,25,25,25   /* 7*3 + 4 (PRES) */
c_22:           .long 22,22,22,22   /* 7*3 + 1 (VELX) */
c_26:           .long 26,26,26,26   /* 7*3 + 5 (GAMC) */
c_inc:          .long 0,1,2,3

/* Pressure index deltas (7 * delta) for base_i + delta */
pres_d_m3:      .long -21,-21,-21,-21
pres_d_m2:      .long -14,-14,-14,-14
pres_d_m1:      .long -7,-7,-7,-7
pres_d_p1:      .long 7,7,7,7
pres_d_p2:      .long 14,14,14,14
pres_d_p3:      .long 21,21,21,21

/* Velocity index deltas */
velx_d_m2:      .long -14,-14,-14,-14
velx_d_m1:      .long -7,-7,-7,-7
velx_d_p1:      .long 7,7,7,7
velx_d_p2:      .long 14,14,14,14

/* Gamma index deltas */
gamc_d_m1:      .long -7,-7,-7,-7
gamc_d_p1:      .long 7,7,7,7

/* Floating-point constants */
c_1:            .double 1.0
c_0:            .double 0.0
c_0_1:          .double 0.1
c_0_5:          .double 0.5
c_0_85:         .double 0.85
c_0_75:         .double 0.75
c_0_25:         .double 0.25
c_1e_99:        .double 1e-99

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

    /* Preload constant 7 into xmm7 */
    vmovdqa c_7(%rip), %xmm7

    /* Main vector loop */
.align 16
.Lvector_loop:
    /* --- Generate base_i = [i0, i0+1, i0+2, i0+3] in xmm0 --- */
    vmovdqa c_inc(%rip), %xmm0
    vpbroadcastd %r9d, %xmm1
    vpaddd %xmm1, %xmm0, %xmm0        /* xmm0 = base_i */

    /* --- Compute base indices for each variable --- */
    /* base_idx_pres = 7*base_i + 25 -> xmm1 */
    vpmulld %xmm7, %xmm0, %xmm1
    vpaddd c_25(%rip), %xmm1, %xmm1

    /* base_idx_velx = 7*base_i + 22 -> xmm2 */
    vpmulld %xmm7, %xmm0, %xmm2
    vpaddd c_22(%rip), %xmm2, %xmm2

    /* base_idx_gamc = 7*base_i + 26 -> xmm3 */
    vpmulld %xmm7, %xmm0, %xmm3
    vpaddd c_26(%rip), %xmm3, %xmm3

    /* --- Initialize all-ones mask in ymm15 for gathers --- */
    vpcmpeqd %ymm15, %ymm15, %ymm15

    /* --- Gather PRES (7 values) into ymm0-ymm6 --- */
    /* ymm0 = pres[base_i - 3] */
    vmovdqa %xmm1, %xmm4
    vpaddd pres_d_m3(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm0

    /* ymm1 = pres[base_i - 2] */
    vmovdqa %xmm1, %xmm4
    vpaddd pres_d_m2(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm1

    /* ymm2 = pres[base_i - 1] */
    vmovdqa %xmm1, %xmm4
    vpaddd pres_d_m1(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm2

    /* ymm3 = pres[base_i] */
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm3

    /* ymm4 = pres[base_i + 1] */
    vmovdqa %xmm1, %xmm4
    vpaddd pres_d_p1(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm4

    /* ymm5 = pres[base_i + 2] */
    vmovdqa %xmm1, %xmm4
    vpaddd pres_d_p2(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm5

    /* ymm6 = pres[base_i + 3] */
    vmovdqa %xmm1, %xmm4
    vpaddd pres_d_p3(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm6

    /* --- Gather VELX (5 values) into ymm7-ymm11 --- */
    /* ymm7 = velx[base_i - 2] */
    vmovdqa %xmm2, %xmm4
    vpaddd velx_d_m2(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm7

    /* ymm8 = velx[base_i - 1] */
    vmovdqa %xmm2, %xmm4
    vpaddd velx_d_m1(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm8

    /* ymm9 = velx[base_i] */
    vgatherdpd %ymm15, (%rsi, %xmm2, 8), %ymm9

    /* ymm10 = velx[base_i + 1] */
    vmovdqa %xmm2, %xmm4
    vpaddd velx_d_p1(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm10

    /* ymm11 = velx[base_i + 2] */
    vmovdqa %xmm2, %xmm4
    vpaddd velx_d_p2(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm11

    /* --- Gather GAMC (3 values) into ymm12-ymm14 --- */
    /* ymm12 = gamc[base_i - 1] */
    vmovdqa %xmm3, %xmm4
    vpaddd gamc_d_m1(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm12

    /* ymm13 = gamc[base_i] */
    vgatherdpd %ymm15, (%rsi, %xmm3, 8), %ymm13

    /* ymm14 = gamc[base_i + 1] */
    vmovdqa %xmm3, %xmm4
    vpaddd gamc_d_p1(%rip), %xmm4, %xmm4
    vgatherdpd %ymm15, (%rsi, %xmm4, 8), %ymm14

    /* --- Initialize m = 1.0 in ymm15 --- */
    vbroadcastsd c_1(%rip), %ymm15

    /* ================================================================
     * ii = -1 block (uses cell = base_i - 1)
     * Pm2=ymm0, Pm1=ymm1, P0=ymm2, Pp1=ymm3, Pp2=ymm4
     * Vm1=ymm7, Vp1=ymm9, G0=ymm12
     * Preserved for later: ymm1,2,3,4,5,6, ymm8,9,10,11, ymm13,14
     * Temporaries: ymm0, ymm5, ymm6, ymm7 (dead after cond)
     ================================================================ */
    /* dp2 = Pp2 - Pm2 = ymm4 - ymm0 -> ymm5 */
    vsubpd %ymm0, %ymm4, %ymm5
    /* dp = Pp1 - Pm1 = ymm3 - ymm1 -> ymm0 (overwrite Pm2) */
    vsubpd %ymm1, %ymm3, %ymm0
    /* ad = |dp| -> ymm0 */
    vmovdqa c_sign_mask(%rip), %ymm1
    vandpd %ymm1, %ymm0, %ymm0
    /* ad2 = |dp2| -> ymm5 */
    vandpd %ymm1, %ymm5, %ymm5
    /* beta = ad / max(ad2, 1e-99) -> ymm6 */
    vbroadcastsd c_1e_99(%rip), %ymm1
    vmaxpd %ymm1, %ymm5, %ymm5
    vdivpd %ymm5, %ymm0, %ymm6          /* ymm6 = beta */
    /* z = ad / (G0 * P0) -> ymm5 */
    vmulpd %ymm12, %ymm2, %ymm5         /* G0 * P0 */
    vdivpd %ymm5, %ymm0, %ymm5          /* ymm5 = z */
    /* f = (0.85 - beta) / 0.1 -> ymm0 */
    vbroadcastsd c_0_85(%rip), %ymm0
    vsubpd %ymm6, %ymm0, %ymm0
    vbroadcastsd c_0_1(%rip), %ymm1
    vdivpd %ymm1, %ymm0, %ymm0
    /* clamp f to [0,1] */
    vbroadcastsd c_0(%rip), %ymm1
    vmaxpd %ymm1, %ymm0, %ymm0
    vbroadcastsd c_1(%rip), %ymm1
    vminpd %ymm1, %ymm0, %ymm0          /* ymm0 = f */
    /* cond = (Vp1 < Vm1) = (ymm9 < ymm7) -> mask in ymm7 (Vm1 dead) */
    vcmppd $1, %ymm7, %ymm9, %ymm7      /* ymm7 = mask */
    /* fz = (0.75 - z) / 0.5 -> ymm6 */
    vbroadcastsd c_0_75(%rip), %ymm6
    vsubpd %ymm5, %ymm6, %ymm6
    vbroadcastsd c_0_5(%rip), %ymm1
    vdivpd %ymm1, %ymm6, %ymm6
    /* clamp fz to [0,1] */
    vbroadcastsd c_0(%rip), %ymm1
    vmaxpd %ymm1, %ymm6, %ymm6
    vbroadcastsd c_1(%rip), %ymm1
    vminpd %ymm1, %ymm6, %ymm6          /* ymm6 = fz */
    /* f_true = max(f, fz) -> ymm0 */
    vmaxpd %ymm6, %ymm0, %ymm0
    /* Blend: f = cond ? f_true : 1.0 */
    vandpd %ymm7, %ymm0, %ymm0          /* mask & f_true */
    vandnpd %ymm7, %ymm15, %ymm6        /* ~mask & 1.0 (ymm15 is m=1.0 here) */
    vorpd %ymm6, %ymm0, %ymm0           /* ymm0 = f */
    /* m = min(m, f) */
    vminpd %ymm0, %ymm15, %ymm15

    /* ================================================================
     * ii = 0 block (uses cell = base_i)
     * Pm2=ymm1, Pm1=ymm2, P0=ymm3, Pp1=ymm4, Pp2=ymm5
     * Vm1=ymm8, Vp1=ymm10, G0=ymm13
     * Preserved for later: ymm2,3,4,5,6, ymm9,10,11, ymm14
     * Temporaries: ymm0, ymm1, ymm7, ymm8 (dead after cond)
     ================================================================ */
    /* dp2 = Pp2 - Pm2 = ymm5 - ymm1 -> ymm0 */
    vsubpd %ymm1, %ymm5, %ymm0
    /* dp = Pp1 - Pm1 = ymm4 - ymm2 -> ymm1 (overwrite Pm2) */
    vsubpd %ymm2, %ymm4, %ymm1
    /* ad = |dp| -> ymm1 */
    vmovdqa c_sign_mask(%rip), %ymm6
    vandpd %ymm6, %ymm1, %ymm1
    /* ad2 = |dp2| -> ymm0 */
    vandpd %ymm6, %ymm0, %ymm0
    /* beta = ad / max(ad2, 1e-99) -> ymm6 */
    vbroadcastsd c_1e_99(%rip), %ymm7
    vmaxpd %ymm7, %ymm0, %ymm0
    vdivpd %ymm0, %ymm1, %ymm6          /* ymm6 = beta */
    /* z = ad / (G0 * P0) -> ymm0 */
    vmulpd %ymm13, %ymm3, %ymm0         /* G0 * P0 */
    vdivpd %ymm0, %ymm1, %ymm0          /* ymm0 = z */
    /* f = (0.85 - beta) / 0.1 -> ymm1 */
    vbroadcastsd c_0_85(%rip), %ymm1
    vsubpd %ymm6, %ymm1, %ymm1
    vbroadcastsd c_0_1(%rip), %ymm7
    vdivpd %ymm7, %ymm1, %ymm1
    /* clamp f to [0,1] */
    vbroadcastsd c_0(%rip), %ymm7
    vmaxpd %ymm7, %ymm1, %ymm1
    vbroadcastsd c_1(%rip), %ymm7
    vminpd %ymm7, %ymm1, %ymm1          /* ymm1 = f */
    /* cond = (Vp1 < Vm1) = (ymm10 < ymm8) -> mask in ymm8 (Vm1 dead) */
    vcmppd $1, %ymm8, %ymm10, %ymm8     /* ymm8 = mask */
    /* fz = (0.75 - z) / 0.5 -> ymm6 */
    vbroadcastsd c_0_75(%rip), %ymm6
    vsubpd %ymm0, %ymm6, %ymm6
    vbroadcastsd c_0_5(%rip), %ymm7
    vdivpd %ymm7, %ymm6, %ymm6
    /* clamp fz to [0,1] */
    vbroadcastsd c_0(%rip), %ymm7
    vmaxpd %ymm7, %ymm6, %ymm6
    vbroadcastsd c_1(%rip), %ymm7
    vminpd %ymm7, %ymm6, %ymm6          /* ymm6 = fz */
    /* f_true = max(f, fz) -> ymm1 */
    vmaxpd %ymm6, %ymm1, %ymm1
    /* Blend: f = cond ? f_true : 1.0 */
    vandpd %ymm8, %ymm1, %ymm1          /* mask & f_true */
    vandnpd %ymm8, %ymm15, %ymm6        /* ~mask & 1.0 */
    vorpd %ymm6, %ymm1, %ymm1           /* ymm1 = f */
    /* m = min(m, f) */
    vminpd %ymm1, %ymm15, %ymm15

    /* ================================================================
     * ii = 1 block (uses cell = base_i + 1)
     * Pm2=ymm2, Pm1=ymm3, P0=ymm4, Pp1=ymm5, Pp2=ymm6
     * Vm1=ymm9, Vp1=ymm11, G0=ymm14
     * All data registers dead after this block.
     * Temporaries: any.
     ================================================================ */
    /* dp2 = Pp2 - Pm2 = ymm6 - ymm2 -> ymm0 */
    vsubpd %ymm2, %ymm6, %ymm0
    /* dp = Pp1 - Pm1 = ymm5 - ymm3 -> ymm1 */
    vsubpd %ymm3, %ymm5, %ymm1
    /* ad = |dp| -> ymm1 */
    vmovdqa c_sign_mask(%rip), %ymm6
    vandpd %ymm6, %ymm1, %ymm1
    /* ad2 = |dp2| -> ymm0 */
    vandpd %ymm6, %ymm0, %ymm0
    /* beta = ad / max(ad2, 1e-99) -> ymm6 */
    vbroadcastsd c_1e_99(%rip), %ymm7
    vmaxpd %ymm7, %ymm0, %ymm0
    vdivpd %ymm0, %ymm1, %ymm6          /* ymm6 = beta */
    /* z = ad / (G0 * P0) -> ymm0 */
    vmulpd %ymm14, %ymm4, %ymm0         /* G0 * P0 */
    vdivpd %ymm0, %ymm1, %ymm0          /* ymm0 = z */
    /* f = (0.85 - beta) / 0.1 -> ymm1 */
    vbroadcastsd c_0_85(%rip), %ymm1
    vsubpd %ymm6, %ymm1, %ymm1
    vbroadcastsd c_0_1(%rip), %ymm7
    vdivpd %ymm7, %ymm1, %ymm1
    /* clamp f to [0,1] */
    vbroadcastsd c_0(%rip), %ymm7
    vmaxpd %ymm7, %ymm1, %ymm1
    vbroadcastsd c_1(%rip), %ymm7
    vminpd %ymm7, %ymm1, %ymm1          /* ymm1 = f */
    /* cond = (Vp1 < Vm1) = (ymm11 < ymm9) -> mask in ymm9 */
    vcmppd $1, %ymm9, %ymm11, %ymm9     /* ymm9 = mask */
    /* fz = (0.75 - z) / 0.5 -> ymm6 */
    vbroadcastsd c_0_75(%rip), %ymm6
    vsubpd %ymm0, %ymm6, %ymm6
    vbroadcastsd c_0_5(%rip), %ymm7
    vdivpd %ymm7, %ymm6, %ymm6
    /* clamp fz to [0,1] */
    vbroadcastsd c_0(%rip), %ymm7
    vmaxpd %ymm7, %ymm6, %ymm6
    vbroadcastsd c_1(%rip), %ymm7
    vminpd %ymm7, %ymm6, %ymm6          /* ymm6 = fz */
    /* f_true = max(f, fz) -> ymm1 */
    vmaxpd %ymm6, %ymm1, %ymm1
    /* Blend: f = cond ? f_true : 1.0 */
    vandpd %ymm9, %ymm1, %ymm1          /* mask & f_true */
    vandnpd %ymm9, %ymm15, %ymm6        /* ~mask & 1.0 */
    vorpd %ymm6, %ymm1, %ymm1           /* ymm1 = f */
    /* m = min(m, f) */
    vminpd %ymm1, %ymm15, %ymm15

    /* --- Store result --- */
    vmovupd %ymm15, (%rdx, %r9, 8)

    /* --- Loop increment --- */
    addq    $4, %r9
    decq    %r8
    jnz     .Lvector_loop

    /* --- Scalar remainder loop --- */
    movq    %rdi, %r8
    andq    $3, %r8
    jz      .Ldone

.Lscalar_loop:
    /* r9 = current i, r8 = remaining count */
    /* Process one i per iteration */
    movsd   c_1(%rip), %xmm13           /* m = 1.0 */
    movl    $-1, %esi                   /* ii = -1 */
.Lscalar_ii_loop:
    /* cell = i + ii */
    movq    %r9, %rax
    addq    %rsi, %rax                  /* cell */

    /* base_idx = 7*(cell+3) */
    leaq    (%rax,%rax,2), %rcx         /* 3*cell */
    leaq    (%rcx,%rax,4), %rcx         /* 7*cell */
    addq    $21, %rcx                   /* 7*(cell+3) */

    /* q_base = q + 8*base_idx */
    leaq    (%rsi,%rcx,8), %rdi         /* q_base */

    /* Load PRES at cell-2, cell-1, cell, cell+1, cell+2 */
    /* PRES offset = 4 -> 56*delta + 32 */
    movsd   -80(%rdi), %xmm0            /* Pm2 (delta=-2) */
    movsd   -24(%rdi), %xmm1            /* Pm1 (delta=-1) */
    movsd   32(%rdi), %xmm2             /* P0  (delta=0) */
    movsd   88(%rdi), %xmm3             /* Pp1 (delta=1) */
    movsd   144(%rdi), %xmm4            /* Pp2 (delta=2) */

    /* Load VELX at cell-1, cell+1 */
    /* VELX offset = 1 -> 56*delta + 8 */
    movsd   -48(%rdi), %xmm5            /* Vm1 (delta=-1) */
    movsd   64(%rdi), %xmm6             /* Vp1 (delta=1) */

    /* Load GAMC at cell */
    /* GAMC offset = 5 -> 56*delta + 40 */
    movsd   40(%rdi), %xmm7             /* G0  (delta=0) */

    /* dp = Pp1 - Pm1 -> xmm8 */
    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    /* dp2 = Pp2 - Pm2 -> xmm9 */
    movsd   %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    /* ad = |dp| -> xmm8 */
    andpd   c_sign_mask(%rip), %xmm8
    /* ad2 = |dp2| -> xmm9 */
    andpd   c_sign_mask(%rip), %xmm9
    /* beta = ad / max(ad2, 1e-99) -> xmm10 */
    movsd   %xmm9, %xmm10
    maxsd   c_1e_99(%rip), %xmm10
    divsd   %xmm10, %xmm8               /* xmm8 = beta */
    /* z = ad / (G0 * P0) -> xmm11 */
    movsd   %xmm8, %xmm11               /* save beta */
    mulsd   %xmm2, %xmm7                /* G0 * P0 in xmm7 */
    /* ad is in xmm9? No, ad2 in xmm9. ad was in xmm8 before div, now beta. Need ad. */
    /* Recompute ad from dp? dp = xmm3 - xmm1. We have xmm3, xmm1. */
    /* Actually we can keep ad in xmm8 before dividing. Let's use xmm12 for ad. */
    movsd   %xmm8, %xmm12               /* xmm12 = ad (but xmm8 is beta now) */
    /* Wait, we did divsd %xmm10, %xmm8 -> xmm8 = beta. ad is lost. */
    /* So save ad before div: */
    /* Let's restart the computation with clear registers. */
    /* We have xmm8=dp, xmm9=dp2. */
    movsd   %xmm8, %xmm12               /* ad = |dp| */
    movsd   %xmm9, %xmm10               /* ad2 = |dp2| */
    andpd   c_sign_mask(%rip), %xmm12
    andpd   c_sign_mask(%rip), %xmm10
    movsd   %xmm10, %xmm11
    maxsd   c_1e_99(%rip), %xmm11
    divsd   %xmm11, %xmm12              /* xmm12 = beta */
    mulsd   %xmm2, %xmm7                /* G0*P0 */
    divsd   %xmm7, %xmm10               /* xmm10 = z (ad was in xmm10? No, ad2 was in xmm10. ad is in xmm12 before div? No.) */
    /* Messy. Let's just use more registers and be explicit. */
    /* xmm0=Pm2, xmm1=Pm1, xmm2=P0, xmm3=Pp1, xmm4=Pp2, xmm5=Vm1, xmm6=Vp1, xmm7=G0 */
    /* xmm8=ad, xmm9=ad2, xmm10=beta, xmm11=z, xmm12=f, xmm13=m, xmm14=fz, xmm15=tmp */

    /* dp = xmm3 - xmm1 */
    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    /* dp2 = xmm4 - xmm0 */
    movsd   %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    /* ad = |dp| */
    andpd   c_sign_mask(%rip), %xmm8
    /* ad2 = |dp2| */
    andpd   c_sign_mask(%rip), %xmm9
    /* beta = ad / max(ad2, 1e-99) */
    movsd   %xmm9, %xmm10
    maxsd   c_1e_99(%rip), %xmm10
    divsd   %xmm10, %xmm8               /* xmm8 = beta */
    /* z = ad / (G0 * P0) */
    mulsd   %xmm2, %xmm7                /* G0*P0 */
    /* ad is in xmm9? No, ad2 in xmm9. ad was in xmm8, now beta. Need ad. */
    /* So copy ad to xmm11 before div */
    movsd   %xmm8, %xmm11               /* save beta? No, save ad. But ad is in xmm8 before div. */
    /* Let's do: */
    /* xmm8 = ad, xmm9 = ad2 */
    movsd   %xmm8, %xmm11               /* xmm11 = ad */
    movsd   %xmm9, %xmm10
    maxsd   c_1e_99(%rip), %xmm10
    divsd   %xmm10, %xmm8               /* xmm8 = beta */
    divsd   %xmm7, %xmm11               /* xmm11 = z */
    /* f = (0.85 - beta) / 0.1 */
    movsd   c_0_85(%rip), %xmm12
    subsd   %xmm8, %xmm12
    divsd   c_0_1(%rip), %xmm12
    /* clamp f */
    maxsd   c_0(%rip), %xmm12
    minsd   c_1(%rip), %xmm12
    /* cond = Vp1 < Vm1 (xmm6 < xmm5) */
    ucomisd %xmm5, %xmm6
    jnb     .Lelse_ii
    /* fz = (0.75 - z) / 0.5 */
    movsd   c_0_75(%rip), %xmm14
    subsd   %xmm11, %xmm14
    divsd   c_0_5(%rip), %xmm14
    /* clamp fz */
    maxsd   c_0(%rip), %xmm14
    minsd   c_1(%rip), %xmm14
    /* f = max(f, fz) */
    maxsd   %xmm14, %xmm12
    jmp     .Lend_ii
.Lelse_ii:
    movsd   c_1(%rip), %xmm12
.Lend_ii:
    /* m = min(m, f) */
    minsd   %xmm12, %xmm13

    /* Next ii */
    incq    %rsi
    cmpq    $2, %rsi
    jle     .Lscalar_ii_loop

    /* Store m to flat[i] */
    movsd   %xmm13, (%rdx,%r9,8)

    /* Next i */
    incq    %r9
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    popq    %rbp
    ret

.size spark_flattening, .-spark_flattening
