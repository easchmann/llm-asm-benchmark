/* spark_flattening: SPARK-style flattening coefficients
 *
 *   void spark_flattening(long n, const double *q, double *flat)
 *
 *   q[7*(i+3)+v] : v = 0 rho, 1 ux, 2 uy, 3 uz, 4 p, 5 gamma, 6 eint
 *   cells -3 .. n+2, 7 doubles (56 bytes) per cell
 *
 *   for j in {i-1, i, i+1}:
 *       d    = |p[j+1] - p[j-1]|
 *       beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
 *       z    = d / (gamma[j] * p[j])
 *       val  = (u[j+1] < u[j-1])
 *              ? max( clamp((0.85-beta)/(0.85-0.75), 0, 1),
 *                     min((0.75-z)/(0.75-0.25), 1) )
 *              : 1
 *   flat[i] = min over the three j
 *
 * Main loop is 4-wide (AVX); the few remaining cells are done scalar.
 */

        .text

/* ---------------------------------------------------------------- *
 * VAL4 : compute val(j) for j = j0, j0+1, j0+2, j0+3  ->  %ymm0
 *        %rax = q + 56*(j0+3)   (base = cell j0)
 *        clobbers %ymm0-%ymm7, keeps %ymm8-%ymm15
 *
 *        cell j0+m is at base + 56*m
 *        fields: ux at +8, p at +32, gamma at +40
 * ---------------------------------------------------------------- */
        .macro VAL4
        /* P0 = p[j0-2 .. j0+1] */
        vmovsd          -80(%rax), %xmm0
        vmovhpd         -24(%rax), %xmm0, %xmm0
        vmovsd          32(%rax), %xmm1
        vmovhpd         88(%rax), %xmm1, %xmm1
        vinsertf128     $1, %xmm1, %ymm0, %ymm0
        /* P1 = p[j0+2 .. j0+5] */
        vmovsd          144(%rax), %xmm1
        vmovhpd         200(%rax), %xmm1, %xmm1
        vmovsd          256(%rax), %xmm2
        vmovhpd         312(%rax), %xmm2, %xmm2
        vinsertf128     $1, %xmm2, %ymm1, %ymm1
        /* sliding windows out of (P0,P1) */
        vperm2f128      $0x21, %ymm1, %ymm0, %ymm2       /* p[j]    */
        vshufpd         $5, %ymm2, %ymm0, %ymm3          /* p[j-1]  */
        vshufpd         $5, %ymm1, %ymm2, %ymm4          /* p[j+1]  */
        /* d = |p[j+1] - p[j-1]| */
        vsubpd          %ymm3, %ymm4, %ymm4
        vandpd          %ymm14, %ymm4, %ymm4
        /* den = max(|p[j+2] - p[j-2]|, 1e-99) */
        vsubpd          %ymm0, %ymm1, %ymm1
        vandpd          %ymm14, %ymm1, %ymm1
        vmaxpd          %ymm10, %ymm1, %ymm1
        /* beta */
        vdivpd          %ymm1, %ymm4, %ymm5
        /* z = d / (gamma[j]*p[j]) */
        vmovsd          40(%rax), %xmm6
        vmovhpd         96(%rax), %xmm6, %xmm6
        vmovsd          152(%rax), %xmm7
        vmovhpd         208(%rax), %xmm7, %xmm7
        vinsertf128     $1, %xmm7, %ymm6, %ymm6
        vmulpd          %ymm2, %ymm6, %ymm6
        vdivpd          %ymm6, %ymm4, %ymm6
        /* a = clamp((0.85-beta)/(0.85-0.75), 0, 1) */
        vsubpd          %ymm5, %ymm13, %ymm5
        vdivpd          %ymm11, %ymm5, %ymm5
        vminpd          %ymm15, %ymm5, %ymm5
        vmaxpd          %ymm9, %ymm5, %ymm5
        /* b = min((0.75-z)/0.5, 1) */
        vsubpd          %ymm6, %ymm12, %ymm6
        vaddpd          %ymm6, %ymm6, %ymm6
        vminpd          %ymm15, %ymm6, %ymm6
        /* val = max(a,b) */
        vmaxpd          %ymm6, %ymm5, %ymm5
        /* u[j-1], u[j+1] */
        vmovsd          64(%rax), %xmm7
        vmovhpd         120(%rax), %xmm7, %xmm7          /* {u[j0+1],u[j0+2]} */
        vmovsd          -48(%rax), %xmm3
        vmovhpd         8(%rax), %xmm3, %xmm3            /* {u[j0-1],u[j0]}   */
        vinsertf128     $1, %xmm7, %ymm3, %ymm3          /* u[j-1] */
        vmovsd          176(%rax), %xmm0
        vmovhpd         232(%rax), %xmm0, %xmm0          /* {u[j0+3],u[j0+4]} */
        vinsertf128     $1, %xmm0, %ymm7, %ymm7          /* u[j+1] */
        /* select: shocked ? val : 1.0 */
        vcmpltpd        %ymm3, %ymm7, %ymm0
        vblendvpd       %ymm0, %ymm5, %ymm15, %ymm0
        .endm

/* ---------------------------------------------------------------- *
 * VAL1 : scalar val(j) -> %xmm0 , %rax = q + 56*(j+3)
 *        clobbers %xmm0-%xmm4
 * ---------------------------------------------------------------- */
        .macro VAL1
        vmovsd          88(%rax), %xmm0
        vsubsd          -24(%rax), %xmm0, %xmm0
        vandpd          %xmm14, %xmm0, %xmm0             /* d */
        vmovsd          144(%rax), %xmm1
        vsubsd          -80(%rax), %xmm1, %xmm1
        vandpd          %xmm14, %xmm1, %xmm1
        vmaxsd          %xmm10, %xmm1, %xmm1             /* den */
        vdivsd          %xmm1, %xmm0, %xmm1              /* beta */
        vmovsd          32(%rax), %xmm2
        vmulsd          40(%rax), %xmm2, %xmm2           /* gamma*p */
        vdivsd          %xmm2, %xmm0, %xmm2              /* z */
        vsubsd          %xmm1, %xmm13, %xmm1
        vdivsd          %xmm11, %xmm1, %xmm1
        vminsd          %xmm15, %xmm1, %xmm1
        vmaxsd          %xmm9, %xmm1, %xmm1              /* a */
        vsubsd          %xmm2, %xmm12, %xmm2
        vaddsd          %xmm2, %xmm2, %xmm2
        vminsd          %xmm15, %xmm2, %xmm2             /* b */
        vmaxsd          %xmm2, %xmm1, %xmm1              /* val */
        vmovsd          64(%rax), %xmm3                  /* u[j+1] */
        vmovsd          -48(%rax), %xmm4                 /* u[j-1] */
        vcmpltsd        %xmm4, %xmm3, %xmm3
        vblendvpd       %xmm3, %xmm1, %xmm15, %xmm0
        .endm

/* ---------------------------------------------------------------- */
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq           %rdi, %rdi
        jle             .Ldone

        vbroadcastsd    .LC_one(%rip),  %ymm15           /* 1.0            */
        vbroadcastsd    .LC_abs(%rip),  %ymm14           /* |.| mask       */
        vbroadcastsd    .LC_p85(%rip),  %ymm13           /* 0.85           */
        vbroadcastsd    .LC_p75(%rip),  %ymm12           /* 0.75           */
        vbroadcastsd    .LC_den(%rip),  %ymm11           /* 0.85-0.75      */
        vbroadcastsd    .LC_tiny(%rip), %ymm10           /* 1e-99          */
        vxorpd          %ymm9, %ymm9, %ymm9              /* 0.0            */

        xorl            %ecx, %ecx                       /* k = 0          */
        movq            %rdi, %r8
        subq            $6, %r8                          /* limit = n-6    */
        js              .Lscalar                         /* n < 6          */

        /* A = val(-1 .. 2) */
        leaq            112(%rsi), %rax                  /* cell j0 = -1   */
        VAL4
        vmovapd         %ymm0, %ymm8
        leaq            336(%rsi), %rax                  /* cell j0 = 3    */

.Lvloop:
        /* B = val(k+3 .. k+6)  (A = val(k-1 .. k+2)) */
        VAL4
        vperm2f128      $0x21, %ymm0, %ymm8, %ymm1       /* [A2,A3,B0,B1]  */
        vshufpd         $5, %ymm1, %ymm8, %ymm2          /* [A1,A2,A3,B0]  */
        vminpd          %ymm2, %ymm8, %ymm2
        vminpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm2, (%rdx, %rcx, 8)
        vmovapd         %ymm0, %ymm8
        addq            $4, %rcx
        addq            $224, %rax
        cmpq            %r8, %rcx
        jle             .Lvloop

.Lscalar:
        cmpq            %rdi, %rcx
        jge             .Ldone
        leaq            2(%rcx), %rax
        imulq           $56, %rax, %rax
        addq            %rsi, %rax                       /* cell j = i-1   */
        vmovapd         %xmm15, %xmm8                    /* acc = 1.0      */
        movl            $3, %r9d
.Lsinner:
        VAL1
        vminsd          %xmm0, %xmm8, %xmm8
        addq            $56, %rax
        decl            %r9d
        jnz             .Lsinner
        vmovsd          %xmm8, (%rdx, %rcx, 8)
        incq            %rcx
        jmp             .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   spark_flattening, .-spark_flattening

/* ---------------------------------------------------------------- */
        .section        .rodata
        .align          8
.LC_one:        .quad   0x3FF0000000000000      /* 1.0                     */
.LC_abs:        .quad   0x7FFFFFFFFFFFFFFF      /* sign mask               */
.LC_p85:        .quad   0x3FEB333333333333      /* 0.85                    */
.LC_p75:        .quad   0x3FE8000000000000      /* 0.75                    */
.LC_den:        .quad   0x3FB9999999999998      /* 0.85 - 0.75 (exact)     */
.LC_tiny:       .double 1e-99

        .section        .note.GNU-stack,"",@progbits
