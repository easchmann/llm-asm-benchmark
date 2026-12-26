/* ni_flattening: PPM-style flattening coefficients
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -2 .. n+1
 *   v=0 density, 1 ux, 2 uy, 3 uz, 4 pressure, 5 gamma, 6 eint
 *   value v of cell i is q[7*(i+2)+v]
 *
 * Per cell i:
 *   dp  = |p_{i+1} - p_{i-1}|
 *   den = max(eta, |p_{i+2} - p_{i-2}|)
 *   b   = dp / den
 *   Z   = dp / (gamma_i * p_i)
 *   a   = max(0, min(1, (0.85 - b)/(0.85 - 0.75)))
 *   f   = (u_{i+1} < u_i) ? max(a, min(1, (0.75 - Z)/(0.75 - 0.25))) : 1
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

/* Build a ymm register from 4 doubles taken with stride 56 bytes,
 * starting at \off(%rsi).  Clobbers xmm0/xmm1. */
.macro  LD4 off, dst
        vmovsd      \off+0(%rsi), %xmm0
        vmovhpd     \off+56(%rsi), %xmm0, %xmm0
        vmovsd      \off+112(%rsi), %xmm1
        vmovhpd     \off+168(%rsi), %xmm1, %xmm1
        vinsertf128 $1, %xmm1, %ymm0, \dst
.endm

ni_flattening:
        test    %rdi, %rdi
        jle     .Lret

        add     $112, %rsi              /* rsi -> cell 0 (density slot)      */
        mov     %rdi, %rcx              /* rcx = remaining cells             */

        cmp     $4, %rcx
        jl      .Ltail

/* ------------------------- 4-wide AVX main loop ------------------------- */
        .p2align 4
.Lvec:
        LD4     88,  %ymm2              /* p_{i+1}                           */
        LD4     -24, %ymm3              /* p_{i-1}                           */
        LD4     144, %ymm4              /* p_{i+2}                           */
        LD4     -80, %ymm5              /* p_{i-2}                           */
        LD4     32,  %ymm6              /* p_i                               */
        LD4     40,  %ymm7              /* gamma_i                           */
        LD4     8,   %ymm8              /* u_i                               */
        LD4     64,  %ymm9              /* u_{i+1}                           */

        vsubpd  %ymm3, %ymm2, %ymm2             /* p_{i+1} - p_{i-1}         */
        vandpd  .LCabs(%rip), %ymm2, %ymm2      /* dp                        */

        vsubpd  %ymm5, %ymm4, %ymm4             /* p_{i+2} - p_{i-2}         */
        vandpd  .LCabs(%rip), %ymm4, %ymm4
        vmaxpd  .LCeta(%rip), %ymm4, %ymm4      /* den = max(eta, |..|)      */

        vdivpd  %ymm4, %ymm2, %ymm10            /* b = dp/den                */

        vmulpd  %ymm6, %ymm7, %ymm11            /* gamma_i * p_i             */
        vdivpd  %ymm11, %ymm2, %ymm11           /* Z = dp/(gamma*p)          */

        vmovapd .LC085(%rip), %ymm12
        vsubpd  %ymm10, %ymm12, %ymm10          /* 0.85 - b                  */
        vdivpd  .LC010(%rip), %ymm10, %ymm10    /* /(0.85-0.75)              */
        vmovapd .LCone(%rip), %ymm13
        vminpd  %ymm13, %ymm10, %ymm10          /* min(1, .)                 */
        vmaxpd  .LCzero(%rip), %ymm10, %ymm10   /* a = max(0, .)             */

        vmovapd .LC075(%rip), %ymm12
        vsubpd  %ymm11, %ymm12, %ymm11          /* 0.75 - Z                  */
        vdivpd  .LC050(%rip), %ymm11, %ymm11    /* /(0.75-0.25)              */
        vminpd  %ymm13, %ymm11, %ymm11          /* min(1, .)                 */
        vmaxpd  %ymm10, %ymm11, %ymm11          /* max(a, .)                 */

        vcmpltpd %ymm8, %ymm9, %ymm12           /* u_{i+1} < u_i ?           */
        vblendvpd %ymm12, %ymm11, %ymm13, %ymm11
        vmovupd %ymm11, (%rdx)

        add     $224, %rsi                      /* 4 cells                   */
        add     $32, %rdx
        sub     $4, %rcx
        cmp     $4, %rcx
        jge     .Lvec

/* ----------------------------- scalar tail ------------------------------ */
.Ltail:
        test    %rcx, %rcx
        jle     .Ldone

        .p2align 4
.Ltloop:
        vmovsd  88(%rsi), %xmm2
        vsubsd  -24(%rsi), %xmm2, %xmm2
        vandpd  .LCabs(%rip), %xmm2, %xmm2      /* dp                        */

        vmovsd  144(%rsi), %xmm4
        vsubsd  -80(%rsi), %xmm4, %xmm4
        vandpd  .LCabs(%rip), %xmm4, %xmm4
        vmaxsd  .LCeta(%rip), %xmm4, %xmm4      /* den                       */

        vdivsd  %xmm4, %xmm2, %xmm10            /* b                         */

        vmovsd  40(%rsi), %xmm11                /* gamma_i                   */
        vmulsd  32(%rsi), %xmm11, %xmm11        /* gamma_i * p_i             */
        vdivsd  %xmm11, %xmm2, %xmm11           /* Z                         */

        vmovsd  .LC085(%rip), %xmm12
        vsubsd  %xmm10, %xmm12, %xmm10
        vdivsd  .LC010(%rip), %xmm10, %xmm10
        vmovsd  .LCone(%rip), %xmm13
        vminsd  %xmm13, %xmm10, %xmm10
        vmaxsd  .LCzero(%rip), %xmm10, %xmm10   /* a                         */

        vmovsd  .LC075(%rip), %xmm12
        vsubsd  %xmm11, %xmm12, %xmm11
        vdivsd  .LC050(%rip), %xmm11, %xmm11
        vminsd  %xmm13, %xmm11, %xmm11
        vmaxsd  %xmm10, %xmm11, %xmm11          /* max(a, .)                 */

        vmovsd  64(%rsi), %xmm9                 /* u_{i+1}                   */
        vmovsd  8(%rsi), %xmm8                  /* u_i                       */
        vcmpltsd %xmm8, %xmm9, %xmm12
        vblendvpd %xmm12, %xmm11, %xmm13, %xmm11
        vmovsd  %xmm11, (%rdx)

        add     $56, %rsi
        add     $8, %rdx
        dec     %rcx
        jnz     .Ltloop

.Ldone:
        vzeroupper
.Lret:
        ret
        .size   ni_flattening, .-ni_flattening

/* ------------------------------ constants ------------------------------- */
        .section .rodata
        .p2align 5
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .p2align 5
.LCeta:
        .double 1e-99
        .double 1e-99
        .double 1e-99
        .double 1e-99
        .p2align 5
.LC085:
        .double 0.85
        .double 0.85
        .double 0.85
        .double 0.85
        .p2align 5
/* 0.85 - 0.75 evaluated in double precision == 0x3FB9999999999998 */
.LC010:
        .quad   0x3FB9999999999998
        .quad   0x3FB9999999999998
        .quad   0x3FB9999999999998
        .quad   0x3FB9999999999998
        .p2align 5
.LC075:
        .double 0.75
        .double 0.75
        .double 0.75
        .double 0.75
        .p2align 5
/* 0.75 - 0.25 == 0.5 exactly */
.LC050:
        .double 0.5
        .double 0.5
        .double 0.5
        .double 0.5
        .p2align 5
.LCone:
        .double 1.0
        .double 1.0
        .double 1.0
        .double 1.0
        .p2align 5
.LCzero:
        .double 0.0
        .double 0.0
        .double 0.0
        .double 0.0

        .section .note.GNU-stack,"",@progbits
