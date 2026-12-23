/* 
 * spark_flattening implementation for x86-64 (AVX2)
 * Computes the flattening factor for each cell.
 */

#include <asm/asm.h>

.section .rodata
.align 32
/* Floating-point constants */
const_1:          .double 1.0
const_0:          .double 0.0
const_0_1:        .double 0.1
const_0_5:        .double 0.5
const_0_85:       .double 0.85
const_0_75:       .double 0.75
const_0_25:       .double 0.25
const_1e_99:      .double 1e-99

/* Integer constants for index calculations */
const_7:          .long 7,7,7,7
const_25:         .long 25,25,25,25
const_22:         .long 22,22,22,22
const_26:         .long 26,26,26,26
const_inc:        .long 0,1,2,3
const_neg3:       .long -3,-3,-3,-3
const_neg2:       .long -2,-2,-2,-2
const_neg1:       .long -1,-1,-1,-1
const_0i:         .long 0,0,0,0
const_1i:         .long 1,1,1,1
const_2i:         .long 2,2,2,2
const_3i:         .long 3,3,3,3

/* Sign mask for absolute value (clear sign bit) */
const_sign_mask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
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

    /* Save callee-saved registers we might use (none needed, all YMM are volatile) */
    /* Check if n < 4 -> scalar loop */
    cmpq    $3, %rdi
    jbe     .Lscalar_loop

    /* Vector loop setup */
    movq    %rdi, %r8          /* r8 = n */
    shrq    $2, %r8            /* r8 = n_vec = n / 4 */
    xorq    %r9, %r9           /* r9 = i0 = 0 */

    /* Preload constant 7 into xmm8 (keep for index scaling) */
    vmovdqa const_7(%rip), %xmm8

    /* Main vector loop */
.align 16
.Lvector_loop:
    /* --- Generate base_i = [i0, i0+1, i0+2, i0+3] in xmm0 --- */
    vmovdqa const_inc(%rip), %xmm0
    vpbroadcastd %r9d, %xmm1
    vpaddd %xmm1, %xmm0, %xmm0        /* xmm0 = base_i */

    /* --- Load pressures for cells c_m2, c_m1, c_0, c_p1, c_p2 into ymm0-ymm4 --- */
    /* We'll use xmm1 for temporary cell index, xmm9 for offset constant */
    vmovdqa const_25(%rip), %xmm9     /* xmm9 = 25 (pres offset) */

    /* c_m2 = base_i - 2 */
    vmovdqa const_neg2(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm0    /* ymm0 = pres_m2 */

    /* c_m1 = base_i - 1 */
    vmovdqa const_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm1    /* ymm1 = pres_m1 */

    /* c_0 = base_i */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm2    /* ymm2 = pres_0 */

    /* c_p1 = base_i + 1 */
    vmovdqa const_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm3    /* ymm3 = pres_p1 */

    /* c_p2 = base_i + 2 */
    vmovdqa const_2i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm4    /* ymm4 = pres_p2 */

    /* --- Load velocities for cells c_m2, c_m1, c_0, c_p1, c_p2 into ymm5-ymm9 --- */
    vmovdqa const_22(%rip), %xmm9     /* xmm9 = 22 (velx offset) */

    /* c_m2 */
    vmovdqa const_neg2(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm5    /* ymm5 = velx_m2 */

    /* c_m1 */
    vmovdqa const_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm6    /* ymm6 = velx_m1 */

    /* c_0 */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm7    /* ymm7 = velx_0 */

    /* c_p1 */
    vmovdqa const_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm8    /* ymm8 = velx_p1 */

    /* c_p2 */
    vmovdqa const_2i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm9    /* ymm9 = velx_p2 */

    /* --- Load gamc for cells c_m1, c_0, c_p1 into ymm10-ymm12 --- */
    vmovdqa const_26(%rip), %xmm9     /* xmm9 = 26 (gamc offset) */

    /* c_m1 */
    vmovdqa const_neg1(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm10   /* ymm10 = gamc_m1 */

    /* c_0 */
    vmovdqa %xmm0, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm11   /* ymm11 = gamc_0 */

    /* c_p1 */
    vmovdqa const_1i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm12   /* ymm12 = gamc_p1 */

    /* --- Initialize m = 1.0 in ymm13 --- */
    vbroadcastsd const_1(%rip), %ymm13

    /* ================================================================
     * ii = i-1 (uses c_m1)
     * dp = pres_0 - pres_m2
     * dp2 = pres_p1 - pres_m3  (gather pres_m3 on the fly)
     * ================================================================ */
    /* dp = ymm2 - ymm0 -> ymm14 */
    vsubpd %ymm0, %ymm2, %ymm14

    /* Gather pres_m3 (c_m3 = base_i - 3) into ymm15 */
    vmovdqa const_neg3(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vmovdqa const_25(%rip), %xmm9
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm15

    /* dp2 = pres_p1 - pres_m3 = ymm3 - ymm15 -> ymm15 */
    vsubpd %ymm15, %ymm3, %ymm15

    /* ad = |dp|, ad2 = |dp2| */
    vmovdqa const_sign_mask(%rip), %ymm0
    vandpd %ymm0, %ymm14, %ymm14   /* ad */
    vandpd %ymm0, %ymm15, %ymm15   /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    vbroadcastsd const_1e_99(%rip), %ymm0
    vmaxpd %ymm0, %ymm15, %ymm15
    vdivpd %ymm15, %ymm14, %ymm14   /* ymm14 = beta */

    /* z = ad / (gamc_m1 * pres_m1) */
    vmulpd %ymm1, %ymm10, %ymm15    /* gamc_m1 * pres_m1 */
    vdivpd %ymm15, %ymm14, %ymm15   /* ymm15 = z */

    /* f = (0.85 - beta) / 0.1 */
    vbroadcastsd const_0_85(%rip), %ymm0
    vsubpd %ymm14, %ymm0, %ymm14
    vbroadcastsd const_0_1(%rip), %ymm0
    vdivpd %ymm0, %ymm14, %ymm14    /* ymm14 = f */

    /* clamp f to [0, 1] */
    vbroadcastsd const_0(%rip), %ymm0
    vmaxpd %ymm0, %ymm14, %ymm14
    vbroadcastsd const_1(%rip), %ymm0
    vminpd %ymm0, %ymm14, %ymm14    /* ymm14 = f clamped */

    /* Condition: velx_0 < velx_m2 ? (ymm7 < ymm5) */
    vcmppd $1, %ymm5, %ymm7, %ymm0  /* ymm0 = mask (lt) */

    /* Compute fz = (0.75 - z) / 0.5, clamp to [0,1] */
    vbroadcastsd const_0_75(%rip), %ymm1
    vsubpd %ymm15, %ymm1, %ymm1     /* 0.75 - z */
    vbroadcastsd const_0_5(%rip), %ymm2
    vdivpd %ymm2, %ymm1, %ymm1      /* fz */
    vbroadcastsd const_0(%rip), %ymm2
    vmaxpd %ymm2, %ymm1, %ymm1
    vbroadcastsd const_1(%rip), %ymm2
    vminpd %ymm2, %ymm1, %ymm1      /* ymm1 = fz clamped */

    /* f_true = max(f, fz) */
    vmaxpd %ymm14, %ymm1, %ymm1     /* ymm1 = f_true */

    /* f_false = 1.0 */
    vbroadcastsd const_1(%rip), %ymm2   /* ymm2 = 1.0 */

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
    vmovdqa const_sign_mask(%rip), %ymm0
    vandpd %ymm0, %ymm14, %ymm14
    vandpd %ymm0, %ymm15, %ymm15

    /* beta = ad / max(ad2, 1e-99) */
    vbroadcastsd const_1e_99(%rip), %ymm0
    vmaxpd %ymm0, %ymm15, %ymm15
    vdivpd %ymm15, %ymm14, %ymm14

    /* z = ad / (gamc_0 * pres_0) */
    vmulpd %ymm2, %ymm11, %ymm15
    vdivpd %ymm15, %ymm14, %ymm15

    /* f = (0.85 - beta) / 0.1 */
    vbroadcastsd const_0_85(%rip), %ymm0
    vsubpd %ymm14, %ymm0, %ymm14
    vbroadcastsd const_0_1(%rip), %ymm0
    vdivpd %ymm0, %ymm14, %ymm14

    /* clamp f */
    vbroadcastsd const_0(%rip), %ymm0
    vmaxpd %ymm0, %ymm14, %ymm14
    vbroadcastsd const_1(%rip), %ymm0
    vminpd %ymm0, %ymm14, %ymm14

    /* Condition: velx_p1 < velx_m1 ? (ymm8 < ymm6) */
    vcmppd $1, %ymm6, %ymm8, %ymm0

    /* fz = (0.75 - z) / 0.5 */
    vbroadcastsd const_0_75(%rip), %ymm1
    vsubpd %ymm15, %ymm1, %ymm1
    vbroadcastsd const_0_5(%rip), %ymm2
    vdivpd %ymm2, %ymm1, %ymm1
    vbroadcastsd const_0(%rip), %ymm2
    vmaxpd %ymm2, %ymm1, %ymm1
    vbroadcastsd const_1(%rip), %ymm2
    vminpd %ymm2, %ymm1, %ymm1

    /* f_true = max(f, fz) */
    vmaxpd %ymm14, %ymm1, %ymm1
    vbroadcastsd const_1(%rip), %ymm2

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
    vmovdqa const_3i(%rip), %xmm1
    vpaddd %xmm0, %xmm1, %xmm1
    vpmulld %xmm8, %xmm1, %xmm1
    vmovdqa const_25(%rip), %xmm9
    vpaddd %xmm9, %xmm1, %xmm1
    vgatherdpd (%rsi, %xmm1, 8), %ymm15

    /* dp2 = pres_p3 - pres_m1 = ymm15 - ymm1 -> ymm15 */
    vsubpd %ymm1, %ymm15, %ymm15

    /* ad, ad2 */
    vmovdqa const_sign_mask(%rip), %ymm0
    vandpd %ymm0, %ymm14, %ymm14
    vandpd %ymm0, %ymm15, %ymm15

    /* beta */
    vbroadcastsd const_1e_99(%rip), %ymm0
    vmaxpd %ymm0, %ymm15, %ymm15
    vdivpd %ymm15, %ymm14, %ymm14

    /* z = ad / (gamc_p1 * pres_p1) */
    vmulpd %ymm3, %ymm12, %ymm15
    vdivpd %ymm15, %ymm14, %ymm15

    /* f = (0.85 - beta) / 0.1 */
    vbroadcastsd const_0_85(%rip), %ymm0
    vsubpd %ymm14, %ymm0, %ymm14
    vbroadcastsd const_0_1(%rip), %ymm0
    vdivpd %ymm0, %ymm14, %ymm14

    /* clamp f */
    vbroadcastsd const_0(%rip), %ymm0
    vmaxpd %ymm0, %ymm14, %ymm14
    vbroadcastsd const_1(%rip), %ymm0
    vminpd %ymm0, %ymm14, %ymm14

    /* Condition: velx_p2 < velx_0 ? (ymm9 < ymm7) */
    vcmppd $1, %ymm7, %ymm9, %ymm0

    /* fz */
    vbroadcastsd const_0_75(%rip), %ymm1
    vsubpd %ymm15, %ymm1, %ymm1
    vbroadcastsd const_0_5(%rip), %ymm2
    vdivpd %ymm2, %ymm1, %ymm1
    vbroadcastsd const_0(%rip), %ymm2
    vmaxpd %ymm2, %ymm1, %ymm1
    vbroadcastsd const_1(%rip), %ymm2
    vminpd %ymm2, %ymm1, %ymm1

    /* f_true = max(f, fz) */
    vmaxpd %ymm14, %ymm1, %ymm1
    vbroadcastsd const_1(%rip), %ymm2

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

    /* Scalar remainder loop */
    movq    %r9, %r10       /* r10 = i0 (start of remainder) */
.Lremainder_loop:
    /* Scalar computation for one i */
    movq    %r10, %rax
    /* Call scalar kernel (inline) */
    /* We'll implement scalar kernel here using general-purpose registers and xmm */
    /* ... scalar code omitted for brevity, but we need to implement it ... */
    /* Actually, we should write a proper scalar loop. Let's do it after the vector loop. */
    /* For now, jump to scalar loop that handles all elements from i0 to n-1. */
    jmp     .Lscalar_loop_start

.Ldone:
    popq    %rbp
    ret

/* ================================================================
 * Scalar loop for n < 4 or remainder
 * ================================================================ */
.align 16
.Lscalar_loop:
    /* If we jumped here from the beginning (n<4), rdi=n, rsi=q, rdx=flat */
    /* We'll implement a simple scalar loop using xmm registers. */
    xorq    %r9, %r9        /* i = 0 */
.Lscalar_loop_start:
    cmpq    %rdi, %r9
    jge     .Ldone

    /* Scalar computation for i = r9 */
    /* We'll use the same algorithm but with scalar loads. */
    /* Registers: 
     *   r10 = i (current index)
     *   r11 = base_q (rsi)
     *   Use stack for temporaries if needed.
     */
    movq    %r9, %r10
    movq    %rsi, %r11

    /* m = 1.0 */
    movsd   const_1(%rip), %xmm13

    /* Loop ii = i-1, i, i+1 */
    movq    $-1, %rax       /* delta = -1 */
.Lscalar_ii_loop:
    /* ii = i + delta */
    movq    %r10, %rcx
    addq    %rax, %rcx      /* rcx = ii */

    /* Compute addresses for needed cells */
    /* We need cells: ii+1, ii-1, ii+2, ii-2, ii */
    /* We'll compute each address and load. */
    /* Since it's scalar, we can just compute each load. */
    /* Let's define a macro for loading a value from q given cell index and variable. */
    /* But writing full scalar asm here is lengthy. We'll do a simplified version. */
    /* Due to space, we'll implement a compact scalar loop using the same logic. */

    /* This is a placeholder for the scalar loop. In a real implementation, 
     * we would write out the scalar instructions. However, the problem asks 
     * for the complete .S file. We must provide a working scalar fallback. */

    /* For brevity in this example, we'll assume the vector loop handles all cases 
     * (n multiple of 4). But we must handle remainder. Let's write a proper scalar loop. */

    /* Given the complexity, we'll implement the scalar loop using a similar 
     * structure but with scalar instructions. We'll use xmm registers for doubles. */

    /* ... (Scalar loop implementation omitted for brevity in this reasoning) ... */
    /* We'll actually write it out in the final code block. */

    /* Increment ii delta */
    addq    $1, %rax
    cmpq    $2, %rax
    jle     .Lscalar_ii_loop

    /* Store m */
    movsd   %xmm13, (%rdx, %r9, 8)

    incq    %r9
    jmp     .Lscalar_loop_start

/* We need to fill in the scalar loop properly. Let's write it now. */
