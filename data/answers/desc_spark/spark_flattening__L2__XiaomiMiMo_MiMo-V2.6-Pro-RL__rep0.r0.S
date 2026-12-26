/*
 *   void spark_flattening(long n, const double *q, double *flat);
 *
 * System V AMD64:  rdi = n (>= 1), rsi = q, rdx = flat
 *
 * Layout of q : cell i lives at q + 56*(i+3), 7 doubles per cell
 *   0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *   4 pressure, 5 gamma, 6 internal energy        (i in [-3, n+2])
 *
 * For every cell j in [-1, n]:
 *      dp  = fabs(p[j+1] - p[j-1])
 *      dn  = fmax(eta, fabs(p[j+2] - p[j-2]))      eta = 1e-99
 *      b   = dp / dn
 *      z   = dp / (gamma[j] * p[j])
 *      a   = fmax(0, fmin(1, (0.85 - b) / (0.85 - 0.75)))
 *      c   = fmax(0, fmin(1, (0.75 - z) / (0.75 - 0.25)))
 *      f[j] = (u[j+1] < u[j-1]) ? fmax(a, c) : 1.0
 *      flat[i] = fmin(f[i-1], fmin(f[i], f[i+1]))          i in [0, n-1]
 *
 * f[] is kept in a sliding window of three registers, so no scratch
 * store is needed.  Only scalar SSE/AVX double instructions are used,
 * no other function is called.
 */

        .macro  FLATTEN_CELL ptr        /* result (f_j) in %xmm6 */

        /* dp = |p[j+1] - p[j-1]|  -> %xmm0                               */
        vmovsd   88(\ptr), %xmm0         /* p[j+1]                        */
        vmovsd  -24(\ptr), %xmm1         /* p[j-1]                        */
        vsubsd   %xmm1, %xmm0, %xmm0
        vandpd   .LC_abs(%rip), %xmm0, %xmm0

        /* den = max(eta, |p[j+2] - p[j-2]|) -> %xmm1                     */
        vmovsd  144(\ptr), %xmm1         /* p[j+2]                        */
        vmovsd  -80(\ptr), %xmm2         /* p[j-2]                        */
        vsubsd   %xmm2, %xmm1, %xmm1
        vandpd   .LC_abs(%rip), %xmm1, %xmm1
        vmaxsd   %xmm15, %xmm1, %xmm1

        /* b = dp/den -> %xmm2                                             */
        vdivsd   %xmm1, %xmm0, %xmm2

        /* z = dp/(gamma[j]*p[j]) -> %xmm3                                 */
        vmovsd   32(\ptr), %xmm1         /* p[j]                          */
        vmulsd   40(\ptr), %xmm1, %xmm1  /* gamma[j] * p[j]               */
        vdivsd   %xmm1, %xmm0, %xmm3

        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) -> %xmm1         */
        vsubsd   %xmm2, %xmm14, %xmm1    /* 0.85 - b                      */
        vdivsd   %xmm10, %xmm1, %xmm1    /* / (0.85-0.75)                 */
        vminsd   %xmm12, %xmm1, %xmm1    /* min(1, .)                     */
        vmaxsd   %xmm11, %xmm1, %xmm1    /* max(0, .)                     */

        /* c = max(0, min(1, (0.75 - z) / (0.75 - 0.25))) -> %xmm4         */
        vsubsd   %xmm3, %xmm13, %xmm4    /* 0.75 - z                      */
        vdivsd   %xmm9,  %xmm4, %xmm4    /* / (0.75-0.25)                 */
        vminsd   %xmm12, %xmm4, %xmm4
        vmaxsd   %xmm11, %xmm4, %xmm4

        /* fcond = max(a, c) -> %xmm6                                      */
        vmaxsd   %xmm4, %xmm1, %xmm6

        /* f = (u[j+1] < u[j-1]) ? fcond : 1.0                             */
        vmovsd   64(\ptr), %xmm2         /* u[j+1]                        */
        vmovsd  -48(\ptr), %xmm5         /* u[j-1]                        */
        vcmpltsd %xmm5, %xmm2, %xmm5     /* mask = (u[j+1] < u[j-1])      */
        vandpd   %xmm5, %xmm6, %xmm6     /* fcond where mask set          */
        vandnpd  %xmm12, %xmm5, %xmm1    /* 1.0   where mask clear        */
        vorpd    %xmm1, %xmm6, %xmm6
        .endm


        .text
        .globl  spark_flattening
        .type   spark_flattening, @function
        .p2align 4
spark_flattening:

        testq   %rdi, %rdi
        jle     .Ldone

        /* -------- constants in fixed registers -------- */
        vmovsd  .LC_eta(%rip), %xmm15    /* eta = 1e-99                   */
        vmovsd  .LC_085(%rip), %xmm14    /* 0.85                          */
        vmovsd  .LC_075(%rip), %xmm13    /* 0.75                          */
        vmovsd  .LC_025(%rip), %xmm9     /* 0.25 -> 0.75-0.25 below       */
        vmovsd  .LC_100(%rip), %xmm12    /* 1.0                           */
        vsubsd  %xmm13, %xmm14, %xmm10   /* 0.85 - 0.75                   */
        vsubsd  %xmm9, %xmm13, %xmm9     /* 0.75 - 0.25                   */
        vpxor   %xmm11, %xmm11, %xmm11   /* 0.0                           */

        /* -------- prologue: f[-1], f[0] ---------------- */
        /* q + 56*(-1+3) = q + 112 : start of cell -1      */
        leaq    112(%rsi), %r8
        FLATTEN_CELL %r8
        vmovapd %xmm6, %xmm8             /* f[j-2] = f[-1]                */
        addq    $56, %r8                 /* -> cell 0                     */
        FLATTEN_CELL %r8
        vmovapd %xmm6, %xmm7             /* f[j-1] = f[0]                 */
        addq    $56, %r8                 /* -> cell 1                     */

        movq    %rdi, %r10               /* loop count = n                */
        .p2align 4
.Lloop:
        FLATTEN_CELL %r8                 /* f[j] -> %xmm6                 */
        addq    $56, %r8                 /* -> next cell                  */

        vminsd  %xmm8, %xmm7, %xmm0      /* min(f[j-2], f[j-1])           */
        vminsd  %xmm6, %xmm0, %xmm0      /* min(..., f[j])                */
        vmovsd  %xmm0, (%rdx)            /* flat[i],  i = j-1             */
        addq    $8, %rdx

        vmovapd %xmm7, %xmm8             /* slide the window              */
        vmovapd %xmm6, %xmm7

        decq    %r10
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening


        .section .rodata
        .p2align 4
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .p2align 3
.LC_eta:
        .double 1e-99
.LC_085:
        .double 0.85
.LC_075:
        .double 0.75
.LC_025:
        .double 0.25
.LC_100:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
