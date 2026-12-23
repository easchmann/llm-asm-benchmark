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

    /* Initialize all-ones mask for gathers in ymm14 */
    vpcmpeqd %ymm14, %ymm14, %ymm14   /* ymm14 = all 1s */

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
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm0    /* ymm0 = pres_m2 */

    /* c_m1 = base_i - 1 */
    vmovdqa c_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm1    /* ymm1 = pres_m1 */

    /* c_0 = base_i */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm2    /* ymm2 = pres_0 */

    /* c_p1 = base_i + 1 */
    vmovdqa c_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm3    /* ymm3 = pres_p1 */

    /* c_p2 = base_i + 2 */
    vmovdqa c_2i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm4    /* ymm4 = pres_p2 */

    /* --- Load velocities for cells c_m2, c_m1, c_0, c_p1, c_p2 into ymm5-ymm9 --- */
    vmovdqa c_22(%rip), %xmm9     /* xmm9 = 22 (velx offset) */

    /* c_m2 */
    vmovdqa c_neg2(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm5    /* ymm5 = velx_m2 */

    /* c_m1 */
    vmovdqa c_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm6    /* ymm6 = velx_m1 */

    /* c_0 */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm7    /* ymm7 = velx_0 */

    /* c_p1 */
    vmovdqa c_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm8    /* ymm8 = velx_p1 */

    /* c_p2 */
    vmovdqa c_2i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm9    /* ymm9 = velx_p2 */

    /* --- Load gamc for cells c_m1, c_0, c_p1 into ymm10-ymm12 --- */
    vmovdqa c_26(%rip), %xmm9     /* xmm9 = 26 (gamc offset) */

    /* c_m1 */
    vmovdqa c_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm10   /* ymm10 = gamc_m1 */

    /* c_0 */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm11   /* ymm11 = gamc_0 */

    /* c_p1 */
    vmovdqa c_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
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

    /* Gather pres_m3 (c_m3 = base_i - 3) into ymm15 */
    vmovdqa c_neg3(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vmovdqa c_25(%rip), %xmm9
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm15

    /* dp2 = pres_p1 - pres_m3 = ymm3 - ymm15 -> ymm15 */
    vsubpd %ymm15, %ymm3, %ymm15

    /* ad = |dp|, ad2 = |dp2| */
    vmovdqa c_sign_mask(%rip), %ymm0
    vandpd %ymm0, %ymm14, %ymm14   /* ad */
    vandpd %ymm0, %ymm15, %ymm15   /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    vbroadcastsd c_1e_99(%rip), %ymm0
    vmaxpd %ymm0, %ymm15, %ymm15
    vdivpd %ymm15, %ymm14, %ymm14   /* ymm14 = beta */

    /* z = ad / (gamc_m1 * pres_m1) */
    vmulpd %ymm1, %ymm10, %ymm15    /* gamc_m1 * pres_m1 */
    vdivpd %ymm15, %ymm14, %ymm15   /* ymm15 = z */

    /* f = (0.85 - beta) / 0.1 */
    vbroadcastsd c_0_85(%rip), %ymm0
    vsubpd %ymm14, %ymm0, %ymm14
    vbroadcastsd c_0_1(%rip), %ymm0
    vdivpd %ymm0, %ymm14, %ymm14    /* ymm14 = f */

    /* clamp f to [0, 1] */
    vbroadcastsd c_0(%rip), %ymm0
    vmaxpd %ymm0, %ymm14, %ymm14
    vbroadcastsd c_1(%rip), %ymm0
    vminpd %ymm0, %ymm14, %ymm14    /* ymm14 = f clamped */

    /* Condition: velx_0 < velx_m2 ? (ymm7 < ymm5) */
    vcmppd $1, %ymm5, %ymm7, %ymm0  /* ymm0 = mask (lt) */

    /* Compute fz = (0.75 - z) / 0.5, clamp to [0,1] */
    vbroadcastsd c_0_75(%rip), %ymm1
    vsubpd %ymm15, %ymm1, %ymm1     /* 0.75 - z */
    vbroadcastsd c_0_5(%rip), %ymm2
    vdivpd %ymm2, %ymm1, %ymm1      /* fz */
    vbroadcastsd c_0(%rip), %ymm2
    vmaxpd %ymm2, %ymm1, %ymm1
    vbroadcastsd c_1(%rip), %ymm2
    vminpd %ymm2, %ymm1, %ymm1      /* ymm1 = fz clamped */

    /* f_true = max(f, fz) */
    vmaxpd %ymm14, %ymm1, %ymm1     /* ymm1 = f_true */

    /* f_false = 1.0 */
    vbroadcastsd c_1(%rip), %ymm2   /* ymm2 = 1.0 */

    /* Blend: f = mask ? f_true : f_false using bitwise ops */
    vandpd %ymm0, %ymm1, %ymm1      /* mask & f_true */
    vandnpd %ymm0, %ymm2, %ymm2     /* ~mask & 1.0 */
    vorpd %ymm1, %ymm2, %ymm14      /* ymm14 = f */

    /* m = min(m, f) */
    vminpd %ymm14, %ymm13, %ymm13

    /* ================================================================
     * ii = i (uses c_0)
     * dp = pres_p1 - pres_m1
     * dp2 = pres_p2 - pres_m2
     * ================================================================ */
    /* dp = ymm3 - ymm1 -> ymm14 */
    vsubpd %ymm1, %ymm3, %ymm14
    /* dp2 = ymm4 - ymm0 -> ymm15 */
    vsubpd %ymm0, %ymm4, %ymm15

    /* ad = |dp|, ad2 = |dp2| */
    vmovdqa c_sign_mask(%rip), %ymm0
    vandpd %ymm0, %ymm14, %ymm14
    vandpd %ymm0, %ymm15, %ymm15

    /* beta = ad / max(ad2, 1e-99) */
    vbroadcastsd c_1e_99(%rip), %ymm0
    vmaxpd %ymm0, %ymm15, %ymm15
    vdivpd %ymm15, %ymm14, %ymm14

    /* z = ad / (gamc_0 * pres_0) */
    vmulpd %ymm2, %ymm11, %ymm15
    vdivpd %ymm15, %ymm14, %ymm15

    /* f = (0.85 - beta) / 0.1 */
    vbroadcastsd c_0_85(%rip), %ymm0
    vsubpd %ymm14, %ymm0, %ymm14
    vbroadcastsd c_0_1(%rip), %ymm0
    vdivpd %ymm0, %ymm14, %ymm14

    /* clamp f */
    vbroadcastsd c_0(%rip), %ymm0
    vmaxpd %ymm0, %ymm14, %ymm14
    vbroadcastsd c_1(%rip), %ymm0
    vminpd %ymm0, %ymm14, %ymm14

    /* Condition: velx_p1 < velx_m1 ? (ymm8 < ymm6) */
    vcmppd $1, %ymm6, %ymm8, %ymm0

    /* fz = (0.75 - z) / 0.5 */
    vbroadcastsd c_0_75(%rip), %ymm1
    vsubpd %ymm15, %ymm1, %ymm1
    vbroadcastsd c_0_5(%rip), %ymm2
    vdivpd %ymm2, %ymm1, %ymm1
    vbroadcastsd c_0(%rip), %ymm2
    vmaxpd %ymm2, %ymm1, %ymm1
    vbroadcastsd c_1(%rip), %ymm2
    vminpd %ymm2, %ymm1, %ymm1

    /* f_true = max(f, fz) */
    vmaxpd %ymm14, %ymm1, %ymm1
    vbroadcastsd c_1(%rip), %ymm2

    /* Blend */
    vandpd %ymm0, %ymm1, %ymm1
    vandnpd %ymm0, %ymm2, %ymm2
    vorpd %ymm1, %ymm2, %ymm14

    /* m = min(m, f) */
    vminpd %ymm14, %ymm13, %ymm13

    /* ================================================================
     * ii = i+1 (uses c_p1)
     * dp = pres_p2 - pres_0
     * dp2 = pres_p3 - pres_m1 (gather pres_p3 on the fly)
     * ================================================================ */
    /* dp = ymm4 - ymm2 -> ymm14 */
    vsubpd %ymm2, %ymm4, %ymm14

    /* Gather pres_p3 (c_p3 = base_i + 3) into ymm15 */
    vmovdqa c_3i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vmovdqa c_25(%rip), %xmm9
    vpaddd %xmm9, %xmm1, %xmm1
    vmovdqa %ymm14, %ymm15
    vgatherdpd %ymm15, (%rsi, %xmm1, 8), %ymm15

    /* dp2 = pres_p3 - pres_m1 = ymm15 - ymm1 -> ymm15 */
    vsubpd %ymm1, %ymm15, %ymm15

    /* ad, ad2 */
    vmovdqa c_sign_mask(%rip), %ymm0
    vandpd %ymm0, %ymm14, %ymm14
    vandpd %ymm0, %ymm15, %ymm15

    /* beta */
    vbroadcastsd c_1e_99(%rip), %ymm0
    vmaxpd %ymm0, %ymm15, %ymm15
    vdivpd %ymm15, %ymm14, %ymm14

    /* z = ad / (gamc_p1 * pres_p1) */
    vmulpd %ymm3, %ymm12, %ymm15
    vdivpd %ymm15, %ymm14, %ymm15

    /* f = (0.85 - beta) / 0.1 */
    vbroadcastsd c_0_85(%rip), %ymm0
    vsubpd %ymm14, %ymm0, %ymm14
    vbroadcastsd c_0_1(%rip), %ymm0
    vdivpd %ymm0, %ymm14, %ymm14

    /* clamp f */
    vbroadcastsd c_0(%rip), %ymm0
    vmaxpd %ymm0, %ymm14, %ymm14
    vbroadcastsd c_1(%rip), %ymm0
    vminpd %ymm0, %ymm14, %ymm14

    /* Condition: velx_p2 < velx_0 ? (ymm9 < ymm7) */
    vcmppd $1, %ymm7, %ymm9, %ymm0

    /* fz */
    vbroadcastsd c_0_75(%rip), %ymm1
    vsubpd %ymm15, %ymm1, %ymm1
    vbroadcastsd c_0_5(%rip), %ymm2
    vdivpd %ymm2, %ymm1, %ymm1
    vbroadcastsd c_0(%rip), %ymm2
    vmaxpd %ymm2, %ymm1, %ymm1
    vbroadcastsd c_1(%rip), %ymm2
    vminpd %ymm2, %ymm1, %ymm1

    /* f_true = max(f, fz) */
    vmaxpd %ymm14, %ymm1, %ymm1
    vbroadcastsd c_1(%rip), %ymm2

    /* Blend */
    vandpd %ymm0, %ymm1, %ymm1
    vandnpd %ymm0, %ymm2, %ymm2
    vorpd %ymm1, %ymm2, %ymm14

    /* m = min(m, f) */
    vminpd %ymm14, %ymm13, %ymm13

    /* --- Store m to flat[i0..i0+3] --- */
    vmovupd %ymm13, (%rdx, %r9, 8)

    /* --- Increment i0 by 4, decrement loop counter --- */
    addq    $4, %r9
    decq    %r8
    jnz     .Lvector_loop

    /* Handle remainder elements (n % 4) */
    movq    %rdi, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Ldone

    /* Jump to scalar loop with current i0 in r9 */
    jmp     .Lscalar_loop_start

.Ldone:
    popq    %rbp
    ret

/* ================================================================
 * Scalar loop for n < 4 or remainder
 * ================================================================ */
.align 16
.Lscalar_loop:
    /* Entry from beginning when n < 4 */
    xorq    %r9, %r9        /* i = 0 */

.Lscalar_loop_start:
    cmpq    %rdi, %r9
    jge     .Ldone

    /* Scalar computation for i = r9 */
    /* Registers:
     *   r9 = i
     *   rsi = q
     *   rdx = flat
     *   rdi = n
     *   rax, rcx, r8, r10, r11 = temporaries
     *   xmm13 = m
     */
    movsd   c_1(%rip), %xmm13       /* m = 1.0 */

    movq    $3, %rcx                /* 3 iterations for ii */
    movq    $-1, %r8                /* delta = -1 */

.Lscalar_ii_loop:
    /* ii = i + delta */
    movq    %r9, %r10
    addq    %r8, %r10               /* r10 = ii */

    /* Load p_ip1 = Q(ii+1, PRES) */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $56, %rax, %rax
    addq    $200, %rax              /* 168 + 8*4 */
    addq    %rsi, %rax
    movsd   (%rax), %xmm0           /* p_ip1 */

    /* Load p_im1 = Q(ii-1, PRES) */
    movq    %r10, %rax
    subq    $1, %rax
    imulq   $56, %rax, %rax
    addq    $200, %rax
    addq    %rsi, %rax
    movsd   (%rax), %xmm1           /* p_im1 */

    /* Load p_ip2 = Q(ii+2, PRES) */
    movq    %r10, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    $200, %rax
    addq    %rsi, %rax
    movsd   (%rax), %xmm2           /* p_ip2 */

    /* Load p_im2 = Q(ii-2, PRES) */
    movq    %r10, %rax
    subq    $2, %rax
    imulq   $56, %rax, %rax
    addq    $200, %rax
    addq    %rsi, %rax
    movsd   (%rax), %xmm3           /* p_im2 */

    /* dp = p_ip1 - p_im1 */
    subsd   %xmm1, %xmm0            /* xmm0 = dp */
    /* dp2 = p_ip2 - p_im2 */
    subsd   %xmm3, %xmm2            /* xmm2 = dp2 */

    /* ad = |dp|, ad2 = |dp2| */
    movsd   %xmm0, %xmm4
    andpd   c_sign_mask(%rip), %xmm4   /* xmm4 = ad */
    movsd   %xmm2, %xmm5
    andpd   c_sign_mask(%rip), %xmm5   /* xmm5 = ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    movsd   c_1e_99(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    divsd   %xmm5, %xmm4             /* xmm4 = beta */

    /* Load gamc_ii = Q(ii, GAMC) */
    movq    %r10, %rax
    imulq   $56, %rax, %rax
    addq    $208, %rax              /* 168 + 8*5 */
    addq    %rsi, %rax
    movsd   (%rax), %xmm6           /* gamc_ii */

    /* Load pres_ii = Q(ii, PRES) */
    movq    %r10, %rax
    imulq   $56, %rax, %rax
    addq    $200, %rax
    addq    %rsi, %rax
    movsd   (%rax), %xmm7           /* pres_ii */

    mulsd   %xmm7, %xmm6            /* gamc * pres */

    /* z = ad / (gamc * pres) */
    /* ad is in xmm0 (dp signed), recompute absolute */
    movsd   %xmm0, %xmm8
    andpd   c_sign_mask(%rip), %xmm8   /* xmm8 = ad */
    divsd   %xmm6, %xmm8             /* xmm8 = z */

    /* f = (0.85 - beta) / 0.1 */
    movsd   c_0_85(%rip), %xmm6
    subsd   %xmm4, %xmm6            /* 0.85 - beta */
    movsd   c_0_1(%rip), %xmm7
    divsd   %xmm7, %xmm6            /* xmm6 = f */

    /* clamp f to [0,1] */
    movsd   c_0(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   c_1(%rip), %xmm7
    minsd   %xmm7, %xmm6            /* xmm6 = f clamped */

    /* Condition: Q(ii+1, VELX) < Q(ii-1, VELX) */
    /* velx_ip1 = Q(ii+1, VELX) */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $56, %rax, %rax
    addq    $176, %rax              /* 168 + 8*1 */
    addq    %rsi, %rax
    movsd   (%rax), %xmm7           /* velx_ip1 */

    /* velx_im1 = Q(ii-1, VELX) */
    movq    %r10, %rax
    subq    $1, %rax
    imulq   $56, %rax, %rax
    addq    $176, %rax
    addq    %rsi, %rax
    movsd   (%rax), %xmm9           /* velx_im1 */

    ucomisd %xmm9, %xmm7            /* compare velx_ip1 < velx_im1 */
    jnb     .Lelse_branch           /* if not below (CF=0), jump to else */

    /* Then branch: fz = (0.75 - z) / 0.5, clamp, f = max(f, fz) */
    movsd   c_0_75(%rip), %xmm10
    subsd   %xmm8, %xmm10           /* 0.75 - z */
    movsd   c_0_5(%rip), %xmm11
    divsd   %xmm11, %xmm10          /* fz */
    movsd   c_0(%rip), %xmm11
    maxsd   %xmm11, %xmm10
    movsd   c_1(%rip), %xmm11
    minsd   %xmm11, %xmm10          /* fz clamped */
    maxsd   %xmm6, %xmm10           /* f = max(f, fz) */
    movsd   %xmm10, %xmm6           /* xmm6 = f */
    jmp     .Lend_if

.Lelse_branch:
    movsd   c_1(%rip), %xmm6        /* f = 1.0 */

.Lend_if:
    /* m = min(m, f) */
    minsd   %xmm6, %xmm13

    /* next delta */
    addq    $1, %r8
    decq    %rcx
    jnz     .Lscalar_ii_loop

    /* store m to flat[i] */
    movsd   %xmm13, (%rdx, %r9, 8)

    incq    %r9
    jmp     .Lscalar_loop_start

.size spark_flattening, .-spark_flattening
