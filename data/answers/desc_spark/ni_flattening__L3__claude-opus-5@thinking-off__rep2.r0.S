/* ni_flattening: PPM-style flattening coefficient
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -2 .. n+1.
 *   offset 0 = density
 *          1 = x-velocity
 *          2 = y-velocity
 *          3 = z-velocity
 *          4 = pressure
 *          5 = gamma
 *          6 = internal energy
 *
 * Cell i starts at q + 56*(i+2).
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone                  /* n >= 1 per contract, but be safe */

        /* rsi -> cell 0  (skip the two guard cells: 2*56 = 112 bytes) */
        addq    $112, %rsi

        /* Load constants into registers held across the loop. */
        movapd  .Labsmask(%rip), %xmm8  /* {0x7fff...,0x7fff...}  abs mask   */
        movapd  .Lnum(%rip), %xmm9      /* {0.85, 0.75}  (lane0, lane1)      */
        movapd  .Lden(%rip), %xmm10     /* {0.10, 0.50}                      */
        movapd  .Lone(%rip), %xmm11     /* {1.0, 1.0}                        */
        xorpd   %xmm12, %xmm12          /* {0.0, 0.0}                        */
        movsd   .Ltiny(%rip), %xmm13    /* 1e-99                             */

        .p2align 4
.Lloop:
        /* ---- d = |p[i+1] - p[i-1]| ------------------------------------- */
        movsd   88(%rsi), %xmm0         /* p[i+1] : 56 + 32                  */
        subsd   -24(%rsi), %xmm0        /* p[i-1] : -56 + 32                 */
        andpd   %xmm8, %xmm0            /* d                                 */

        /* ---- den = max(|p[i+2] - p[i-2]|, 1e-99) ----------------------- */
        movsd   144(%rsi), %xmm1        /* p[i+2] : 112 + 32                 */
        subsd   -80(%rsi), %xmm1        /* p[i-2] : -112 + 32                */
        andpd   %xmm8, %xmm1
        maxsd   %xmm13, %xmm1           /* den (floored at 1e-99)            */

        /* ---- g = gamma[i] * p[i] --------------------------------------- */
        movsd   40(%rsi), %xmm2         /* gamma[i]                          */
        mulsd   32(%rsi), %xmm2         /* * p[i]  -> g                      */

        /* ---- packed: {b, z} = {d, d} / {den, g} ------------------------ */
        unpcklpd %xmm0, %xmm0           /* {d, d}                            */
        unpcklpd %xmm2, %xmm1           /* {den, g}                          */
        divpd   %xmm1, %xmm0            /* {b, z}                            */

        /* ---- packed: {(0.85-b)/0.10, (0.75-z)/0.50} -------------------- */
        movapd  %xmm9, %xmm3
        subpd   %xmm0, %xmm3            /* {0.85-b, 0.75-z}                  */
        divpd   %xmm10, %xmm3           /* divide by {0.10, 0.50}            */

        /* Clamp both lanes to [0,1].  Clamping lane 1 low at 0 is safe:
         * lane 0 is already >= 0, so it dominates any negative lane 1 in
         * the max below, and the original expression caps the result at 1
         * anyway.                                                          */
        minpd   %xmm11, %xmm3
        maxpd   %xmm12, %xmm3

        /* ---- horizontal max of the two lanes -------------------------- */
        movapd  %xmm3, %xmm4
        unpckhpd %xmm4, %xmm4           /* lane1 -> low                      */
        maxsd   %xmm4, %xmm3            /* candidate flattening value        */

        /* ---- select: use it only if u[i+1] < u[i], else 1.0 ------------ */
        movsd   64(%rsi), %xmm5         /* u[i+1] : 56 + 8                   */
        movsd   8(%rsi), %xmm6          /* u[i]                              */
        cmpltsd %xmm6, %xmm5            /* mask = (u[i+1] < u[i]) ? ~0 : 0   */
        andpd   %xmm5, %xmm3            /* keep value where mask set         */
        andnpd  %xmm11, %xmm5           /* 1.0 where mask clear              */
        orpd    %xmm5, %xmm3

        movsd   %xmm3, (%rdx)

        addq    $56, %rsi               /* next cell                         */
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 4
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lnum:
        .double 0.85
        .double 0.75
.Lden:
        .double 0.10
        .double 0.50
.Lone:
        .double 1.0
        .double 1.0
.Ltiny:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits
