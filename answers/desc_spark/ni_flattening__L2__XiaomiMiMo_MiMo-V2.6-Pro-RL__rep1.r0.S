/*
 *  ni_flattening(long n, const double *q, double *flat)
 *
 *  q    : n+4 cells (-2 .. n+1), 7 doubles per cell
 *         rho, ux, uy, uz, p, gamma, e   (value v of cell j at q[7*(j+2)+v])
 *  flat : n outputs,  flat[i] for cell i
 *
 *  flat[i] = f_i with
 *      dp = |p[i+1]-p[i-1]|,
 *      b  = dp / max(1e-99, |p[i+2]-p[i-2]|),
 *      Z  = dp / (gamma[i]*p[i]),
 *      a  = max(0, min(1, (0.85-b)/(0.85-0.75))),
 *      g  = min(1, (0.75-Z)/(0.75-0.25)),
 *      f  = (u[i+1] < u[i]) ? max(a,g) : 1
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* rdi = n, rsi = q, rdx = flat                                   */
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r10
        andq    $3, %r10                /* r10 = n & 3   (scalar tail)     */
        shrq    $2, %rdi                /* rdi = n / 4   (vector blocks)   */

        /* ---- constants ------------------------------------------------ */
        vbroadcastsd .LC_abs(%rip), %ymm8   /* 0x7fff...ff  (|.| mask)     */
        vbroadcastsd .LC_eta(%rip), %ymm9   /* 1e-99                       */
        vbroadcastsd .LC_085(%rip), %ymm10  /* 0.85                        */
        vbroadcastsd .LC_100(%rip), %ymm11  /* 1.0                         */
        vbroadcastsd .LC_010(%rip), %ymm12  /* fl(0.85)-0.75 == fl(0.1)    */
        vbroadcastsd .LC_075(%rip), %ymm13  /* 0.75                        */
        vxorpd  %ymm14, %ymm14, %ymm14      /* 0.0                         */

        leaq    112(%rsi), %r8          /* B = q + 56*(i+2),  i = 0        */
        testq   %rdi, %rdi
        je      .Lvec_done

        .p2align 4
.Lvec:
        /* ---- gather 8 streams x 4 values ------------------------------ */
        /* ymm0 = p[i-2] : -80,-24,32,88                                  */
        vmovsd          -80(%r8), %xmm0
        vinsertsd   $1, -24(%r8), %xmm0, %xmm0
        vmovsd           32(%r8), %xmm15
        vinsertsd   $1,  88(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm0, %ymm0

        /* ymm1 = p[i-1] : -24,32,88,144                                  */
        vmovsd          -24(%r8), %xmm1
        vinsertsd   $1,  32(%r8), %xmm1, %xmm1
        vmovsd           88(%r8), %xmm15
        vinsertsd   $1, 144(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm1, %ymm1

        /* ymm2 = p[i]   : 32,88,144,200                                  */
        vmovsd           32(%r8), %xmm2
        vinsertsd   $1,  88(%r8), %xmm2, %xmm2
        vmovsd          144(%r8), %xmm15
        vinsertsd   $1, 200(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm2, %ymm2

        /* ymm3 = p[i+1] : 88,144,200,256                                 */
        vmovsd           88(%r8), %xmm3
        vinsertsd   $1, 144(%r8), %xmm3, %xmm3
        vmovsd          200(%r8), %xmm15
        vinsertsd   $1, 256(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm3, %ymm3

        /* ymm4 = p[i+2] : 144,200,256,312                                */
        vmovsd          144(%r8), %xmm4
        vinsertsd   $1, 200(%r8), %xmm4, %xmm4
        vmovsd          256(%r8), %xmm15
        vinsertsd   $1, 312(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm4, %ymm4

        /* ymm5 = u[i]   : 8,64,120,176                                   */
        vmovsd            8(%r8), %xmm5
        vinsertsd   $1,  64(%r8), %xmm5, %xmm5
        vmovsd          120(%r8), %xmm15
        vinsertsd   $1, 176(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm5, %ymm5

        /* ymm6 = u[i+1] : 64,120,176,232                                 */
        vmovsd           64(%r8), %xmm6
        vinsertsd   $1, 120(%r8), %xmm6, %xmm6
        vmovsd          176(%r8), %xmm15
        vinsertsd   $1, 232(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm6, %ymm6

        /* ymm7 = gamma[i] : 40,96,152,208                                */
        vmovsd           40(%r8), %xmm7
        vinsertsd   $1,  96(%r8), %xmm7, %xmm7
        vmovsd          152(%r8), %xmm15
        vinsertsd   $1, 208(%r8), %xmm15, %xmm15
        vinsertf128 $1, %xmm15, %ymm7, %ymm7

        /* ---- computation --------------------------------------------- */
        vsubpd  %ymm1, %ymm3, %ymm3          /* p[i+1]-p[i-1]              */
        vandpd  %ymm8, %ymm3, %ymm3          /* dp = |p[i+1]-p[i-1]|        */
        vsubpd  %ymm0, %ymm4, %ymm4          /* p[i+2]-p[i-2]              */
        vandpd  %ymm8, %ymm4, %ymm4          /* dd = |p[i+2]-p[i-2]|        */

        vmaxpd  %ymm4, %ymm9, %ymm4          /* den = max(eta, dd)          */
        vdivpd  %ymm4, %ymm3, %ymm1          /* b  = dp/den                 */

        vmulpd  %ymm2, %ymm7, %ymm2          /* gamma*p                    */
        vdivpd  %ymm2, %ymm3, %ymm2          /* Z  = dp/(gamma*p)          */

        vsubpd  %ymm1, %ymm10, %ymm1         /* 0.85 - b                   */
        vdivpd  %ymm12, %ymm1, %ymm1         /* / (0.85-0.75)              */
        vminpd  %ymm11, %ymm1, %ymm1         /* min(1, .)                  */
        vmaxpd  %ymm14, %ymm1, %ymm1         /* a = max(0, min(1,.))       */

        vsubpd  %ymm2, %ymm13, %ymm2         /* 0.75 - Z                   */
        vaddpd  %ymm2, %ymm2, %ymm2          /* / 0.5  (exact doubling)    */
        vminpd  %ymm11, %ymm2, %ymm2         /* min(1, .)                  */
        vmaxpd  %ymm2, %ymm1, %ymm1          /* f' = max(a, .)             */

        vcmppd  $1, %ymm5, %ymm6, %ymm3      /* mask = (u[i+1] < u[i])     */
        vandpd  %ymm3, %ymm1, %ymm2          /* mask & f'                  */
        vandnpd %ymm11, %ymm3, %ymm3         /* !mask & 1.0                */
        vorpd   %ymm3, %ymm2, %ymm2          /* result                     */
        vmovups %ymm2, (%rdx)                /* flat[i..i+3]               */

        addq    $224, %r8                    /* +4 cells (56*4)            */
        addq    $32, %rdx                    /* +4 outputs                 */
        decq    %rdi
        jnz     .Lvec

.Lvec_done:
        testq   %r10, %r10
        je      .Ldone

        /* scalar tail:  r8 = q + 56*(i+2),  rdx = &flat[i]                */
        .p2align 4
.Lscalar:
        vmovsd          -24(%r8), %xmm1      /* p[i-1]                     */
        vmovsd           88(%r8), %xmm3      /* p[i+1]                     */
        vsubsd  %xmm1, %xmm3, %xmm3
        vandpd  %xmm8, %xmm3, %xmm3          /* dp                         */

        vmovsd          -80(%r8), %xmm0      /* p[i-2]                     */
        vmovsd          144(%r8), %xmm4      /* p[i+2]                     */
        vsubsd  %xmm0, %xmm4, %xmm4
        vandpd  %xmm8, %xmm4, %xmm4          /* dd                         */

        vmaxsd  %xmm4, %xmm9, %xmm4          /* den = max(eta, dd)         */
        vdivsd  %xmm4, %xmm3, %xmm1          /* b                          */

        vmovsd           40(%r8), %xmm2      /* gamma[i]                   */
        vmulsd           32(%r8), %xmm2, %xmm2   /* gamma*p                */
        vdivsd  %xmm2, %xmm3, %xmm2          /* Z                          */

        vsubsd  %xmm1, %xmm10, %xmm1         /* 0.85 - b                   */
        vdivsd  %xmm12, %xmm1, %xmm1         /* / (0.85-0.75)              */
        vminsd  %xmm11, %xmm1, %xmm1
        vmaxsd  %xmm14, %xmm1, %xmm1         /* a                          */

        vsubsd  %xmm2, %xmm13, %xmm2         /* 0.75 - Z                   */
        vaddsd  %xmm2, %xmm2, %xmm2          /* / 0.5                      */
        vminsd  %xmm11, %xmm2, %xmm2
        vmaxsd  %xmm2, %xmm1, %xmm1          /* f' = max(a, .)             */

        vmovsd           64(%r8), %xmm3      /* u[i+1]                     */
        vcmpsd  $1, %xmm3, %xmm3, %xmm3      /* placeholder, replaced below*/
.Lscalar_sel:
        /* mask = (u[i+1] < u[i]) : src2 = u[i] at 8(%r8)                  */
        vcmpsd  $1, 8(%r8), %xmm3, %xmm3
        vandpd  %xmm3, %xmm1, %xmm0
        vandnpd %xmm11, %xmm3, %xmm3
        vorpd   %xmm3, %xmm0, %xmm0          /* result                     */
        vmovsd  %xmm0, (%rdx)

        addq    $56, %r8
        addq    $8, %rdx
        decq    %r10
        jnz     .Lscalar

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 3
.LC_abs:
        .quad   0x7fffffffffffffff
.LC_eta:
        .double 1e-99
.LC_085:
        .double 0.85
.LC_100:
        .double 1.0
.LC_010:
        .double 0.1                 /* == fl(0.85) - 0.75 exactly          */
.LC_075:
        .double 0.75

        .section .note.GNU-stack,"",@progbits
