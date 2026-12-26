/*
 * ni_flattening(long n, const double *q, double *flat)
 *
 *   q layout:  n+4 cells numbered -2 .. n+1, 7 doubles per cell
 *     0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *     4 pressure, 5 gamma, 6 internal energy
 *   value v of cell i lives at q[7*(i+2)+v]
 *
 *   flat[i] = min(1, f) with
 *      d1 = |p[i+1]-p[i-1]| ;  d2 = |p[i+2]-p[i-2]|
 *      b  = d1 / max(d2, 1e-99)
 *      z  = d1 / (gamma[i]*p[i])
 *      a  = max(0, min(1, (0.85-b)/0.10))
 *      f  = 1 ; if (u[i+1] < u[i]) f = max(a, min(1, (0.75-z)/0.50))
 *
 *   Implemented with VEX-encoded (AVX) 128-bit scalar double instructions,
 *   two cells per loop iteration plus one scalar tail cell.  No calls,
 *   no stack usage, only caller-saved registers are touched.
 */

        .section .rodata
        .p2align 3
.Lmask: .quad   0x7fffffffffffffff          /* abs() mask for doubles */
.Lone:  .double 1.0
.Lc85:  .double 0.85
.Lc75:  .double 0.75
.Lc01:  .double 0.10
.Ltiny: .double 1e-99

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* rdi = n (long), rsi = q, rdx = flat */

        vmovsd  .Lmask(%rip), %xmm5         /* abs mask      */
        vmovsd  .Ltiny(%rip), %xmm6         /* 1e-99          */
        vmovsd  .Lc85(%rip), %xmm8          /* 0.85            */
        vmovsd  .Lc75(%rip), %xmm9          /* 0.75            */
        vmovsd  .Lc01(%rip), %xmm10         /* 0.10            */
        vmovsd  .Lone(%rip), %xmm11         /* 1.0             */
        vpxor   %xmm12, %xmm12, %xmm12      /* 0.0             */

        movl    $112, %ecx                  /* byte off of cell 0 inside q:
                                               56*(0+2) = 112                    */
        movq    %rdi, %rax
        shrq    %rax                        /* number of 2-cell blocks          */
        jz      .Ltail

        .p2align 4
.Lpairs:
        /* =========================== cell i ============================ */
        /* d1 = |p[i+1] - p[i-1]|                                          */
        vmovsd  88(%rsi,%rcx), %xmm1        /* p[i+1]          */
        vmovsd  -24(%rsi,%rcx), %xmm0       /* p[i-1]          */
        vsubsd  %xmm0, %xmm1, %xmm1
        vandpd  %xmm5, %xmm1, %xmm1         /* d1               */

        /* d2 = |p[i+2] - p[i-2]|                                          */
        vmovsd  144(%rsi,%rcx), %xmm2       /* p[i+2]          */
        vmovsd  -80(%rsi,%rcx), %xmm0       /* p[i-2]          */
        vsubsd  %xmm0, %xmm2, %xmm2
        vandpd  %xmm5, %xmm2, %xmm2         /* d2               */

        /* b = d1 / max(d2, 1e-99)                                         */
        vmaxsd  %xmm6, %xmm2, %xmm2         /* max(d2, tiny)     */
        vdivsd  %xmm2, %xmm1, %xmm3         /* b               */

        /* z = d1 / (gamma[i]*p[i])                                        */
        vmovsd  32(%rsi,%rcx), %xmm0        /* p[i]            */
        vmulsd  40(%rsi,%rcx), %xmm0, %xmm0 /* gamma[i]*p[i]   */
        vdivsd  %xmm0, %xmm1, %xmm4         /* z               */

        /* a = max(0, min(1, (0.85 - b)/0.10))                             */
        vsubsd  %xmm3, %xmm8, %xmm7         /* 0.85 - b        */
        vdivsd  %xmm10, %xmm7, %xmm7        /* / 0.10          */
        vminsd  %xmm11, %xmm7, %xmm7        /* min(1, .)       */
        vmaxsd  %xmm12, %xmm7, %xmm7        /* max(0, .) = a   */

        /* c = (0.75 - z)/0.50  (= 2*(0.75-z), exact)                      */
        vsubsd  %xmm4, %xmm9, %xmm2         /* 0.75 - z        */
        vaddsd  %xmm2, %xmm2, %xmm2         /* / 0.50          */
        vminsd  %xmm11, %xmm2, %xmm2        /* min(1, .)       */
        vmaxsd  %xmm7, %xmm2, %xmm2         /* f = max(a, .)   */

        /* f = (u[i+1] < u[i]) ? f : 1 (branchless blend)                  */
        vmovsd    8(%rsi,%rcx), %xmm0       /* u[i]            */
        vmovsd   64(%rsi,%rcx), %xmm3       /* u[i+1]          */
        vcmpltsd  %xmm0, %xmm3, %xmm0       /* mask            */
        vandpd    %xmm2, %xmm0, %xmm2       /* mask ? f : 0    */
        vandnpd  %xmm11, %xmm0, %xmm3       /* mask ? 0 : 1.0  */
        vorpd     %xmm3, %xmm2, %xmm2
        vminsd   %xmm11, %xmm2, %xmm2       /* min(1, f)       */

        vmovsd   %xmm2, 0(%rdx)             /* flat[i]         */

        /* =========================== cell i+1 ========================== */
        /* identical body with every q displacement shifted by 56 bytes
           (= one cell) and the store moved to 8(%rdx)                     */
        vmovsd  144(%rsi,%rcx), %xmm1       /* p[i+2] = p[(i+1)+1]     */
        vmovsd   32(%rsi,%rcx), %xmm0       /* p[i]   = p[(i+1)-1]     */
        vsubsd  %xmm0, %xmm1, %xmm1
        vandpd  %xmm5, %xmm1, %xmm1         /* d1                     */

        vmovsd  200(%rsi,%rcx), %xmm2       /* p[i+3] = p[(i+1)+2]     */
        vmovsd  -24(%rsi,%rcx), %xmm0       /* p[i-1] = p[(i+1)-2]     */
        vsubsd  %xmm0, %xmm2, %xmm2
        vandpd  %xmm5, %xmm2, %xmm2         /* d2                     */

        vmaxsd  %xmm6, %xmm2, %xmm2
        vdivsd  %xmm2, %xmm1, %xmm3         /* b                     */

        vmovsd   88(%rsi,%rcx), %xmm0       /* p[i+1]                */
        vmulsd   96(%rsi,%rcx), %xmm0, %xmm0 /* gamma[i+1]*p[i+1]    */
        vdivsd  %xmm0, %xmm1, %xmm4         /* z                     */

        vsubsd  %xmm3, %xmm8, %xmm7
        vdivsd  %xmm10, %xmm7, %xmm7
        vminsd  %xmm11, %xmm7, %xmm7
        vmaxsd  %xmm12, %xmm7, %xmm7        /* a                     */

        vsubsd  %xmm4, %xmm9, %xmm2
        vaddsd  %xmm2, %xmm2, %xmm2
        vminsd  %xmm11, %xmm2, %xmm2
        vmaxsd  %xmm7, %xmm2, %xmm2

        vmovsd   64(%rsi,%rcx), %xmm0       /* u[i+1]                */
        vmovsd  120(%rsi,%rcx), %xmm3       /* u[i+2]                */
        vcmpltsd %xmm0, %xmm3, %xmm0
        vandpd   %xmm2, %xmm0, %xmm2
        vandnpd %xmm11, %xmm0, %xmm3
        vorpd    %xmm3, %xmm2, %xmm2
        vminsd  %xmm11, %xmm2, %xmm2

        vmovsd  %xmm2, 8(%rdx)              /* flat[i+1]             */

        addq    $112, %rcx                  /* advance 2 cells in q  */
        addq    $16, %rdx                   /* advance 2 outputs     */
        decq    %rax
        jnz     .Lpairs

.Ltail:                                     /* one leftover cell (odd n) */
        testq   $1, %rdi
        jz      .Ldone

        vmovsd  88(%rsi,%rcx), %xmm1        /* p[i+1]          */
        vmovsd  -24(%rsi,%rcx), %xmm0       /* p[i-1]          */
        vsubsd  %xmm0, %xmm1, %xmm1
        vandpd  %xmm5, %xmm1, %xmm1

        vmovsd  144(%rsi,%rcx), %xmm2       /* p[i+2]          */
        vmovsd  -80(%rsi,%rcx), %xmm0       /* p[i-2]          */
        vsubsd  %xmm0, %xmm2, %xmm2
        vandpd  %xmm5, %xmm2, %xmm2

        vmaxsd  %xmm6, %xmm2, %xmm2
        vdivsd  %xmm2, %xmm1, %xmm3         /* b               */

        vmovsd  32(%rsi,%rcx), %xmm0        /* p[i]            */
        vmulsd  40(%rsi,%rcx), %xmm0, %xmm0 /* gamma[i]*p[i]   */
        vdivsd  %xmm0, %xmm1, %xmm4         /* z               */

        vsubsd  %xmm3, %xmm8, %xmm7
        vdivsd  %xmm10, %xmm7, %xmm7
        vminsd  %xmm11, %xmm7, %xmm7
        vmaxsd  %xmm12, %xmm7, %xmm7        /* a               */

        vsubsd  %xmm4, %xmm9, %xmm2
        vaddsd  %xmm2, %xmm2, %xmm2
        vminsd  %xmm11, %xmm2, %xmm2
        vmaxsd  %xmm7, %xmm2, %xmm2         /* f               */

        vmovsd    8(%rsi,%rcx), %xmm0       /* u[i]            */
        vmovsd   64(%rsi,%rcx), %xmm3       /* u[i+1]          */
        vcmpltsd  %xmm0, %xmm3, %xmm0
        vandpd    %xmm2, %xmm0, %xmm2
        vandnpd  %xmm11, %xmm0, %xmm3
        vorpd     %xmm3, %xmm2, %xmm2
        vminsd   %xmm11, %xmm2, %xmm2       /* min(1, f)       */

        vmovsd   %xmm2, (%rdx)              /* flat[i]         */

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
