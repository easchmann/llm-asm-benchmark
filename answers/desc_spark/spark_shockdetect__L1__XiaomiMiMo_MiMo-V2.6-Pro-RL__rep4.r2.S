        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
        .p2align 4
spark_shockdetect:
        /*
         * rdi = n
         * rsi = q
         * xmm0 = tiny
         * rdx = shock
         *
         * Cell j base address = q + 56*(j+1):
         *     rho = +0,  u = +8,  p = +32,  gamma = +40
         *
         * AT&T operand conventions used below (AVX, 3 operands + imm):
         *     vshufpd $imm, %srcC, %srcB, %dst
         *             dst[0] = srcB[imm & 1],  dst[1] = srcC[(imm >> 1) & 1]
         *     vcmppd  $pred, %right, %left, %mask   ->  mask = (left pred right)
         *     vsubpd  %b, %a, %d                    ->  d = a - b
         *
         * The vector loop processes two cells (i0, i0+1) per iteration;
         * lane 0 holds quantities of cell i0, lane 1 those of cell i0+1.
         */

        vmovddup        %xmm0, %xmm12                   /* [tiny, tiny]   */
        vmovddup        L_half(%rip), %xmm13            /* [0.5, 0.5]     */
        vmovddup        L_tenth(%rip), %xmm14           /* [0.1, 0.1]     */
        vmovddup        L_abs(%rip), %xmm15             /* sign mask      */
        vxorpd          %xmm9, %xmm9, %xmm9             /* 0.0            */

        mov             %rdi, %r8
        and             $1, %r8                         /* n & 1 : tail   */
        shr             $1, %rdi                        /* number of pairs */
        test            %rdi, %rdi
        jz              L_tail

        /* rsi = q + 56*i0 (points at cell i0-1),  rdx = &shock[i0] */
L_pair:
        /* rho(i0-1 .. i0+2) */
        vmovsd          0(%rsi), %xmm0
        vmovsd          56(%rsi), %xmm1
        vunpcklpd       %xmm1, %xmm0, %xmm0             /* rhoA = [rho(i0-1), rho(i0)]     */
        vmovsd          112(%rsi), %xmm1
        vmovsd          168(%rsi), %xmm2
        vunpcklpd       %xmm2, %xmm1, %xmm1             /* rhoB = [rho(i0+1), rho(i0+2)]   */

        /* gamma(i0-1 .. i0+2) */
        vmovsd          40(%rsi), %xmm2
        vmovsd          96(%rsi), %xmm3
        vunpcklpd       %xmm3, %xmm2, %xmm2             /* gA = [g(i0-1), g(i0)]           */
        vmovsd          152(%rsi), %xmm3
        vmovsd          208(%rsi), %xmm4
        vunpcklpd       %xmm4, %xmm3, %xmm3             /* gB = [g(i0+1), g(i0+2)]         */

        /* pressure */
        vmovsd          32(%rsi), %xmm4
        vmovsd          88(%rsi), %xmm5
        vunpcklpd       %xmm5, %xmm4, %xmm4             /* pLo = [p(i0-1), p(i0)]          */
        vmovsd          144(%rsi), %xmm5
        vmovsd          200(%rsi), %xmm6
        vunpcklpd       %xmm6, %xmm5, %xmm5             /* pHi = [p(i0+1), p(i0+2)]        */

        /* x-velocity */
        vmovsd          8(%rsi), %xmm6
        vmovsd          64(%rsi), %xmm7
        vunpcklpd       %xmm7, %xmm6, %xmm6             /* uLo = [u(i0-1), u(i0)]          */
        vmovsd          120(%rsi), %xmm7
        vmovsd          176(%rsi), %xmm8
        vunpcklpd       %xmm8, %xmm7, %xmm7             /* uHi = [u(i0+1), u(i0+2)]        */

        /* pMid = [p(i0), p(i0+1)] = [pLo[1], pHi[0]] */
        vshufpd         $1, %xmm5, %xmm4, %xmm8

        /* cA = [c(i0-1), c(i0)] */
        vmulpd          %xmm4, %xmm2, %xmm2             /* gamma * p                       */
        vmaxpd          %xmm12, %xmm0, %xmm0            /* max(rho, tiny)                  */
        vdivpd          %xmm0, %xmm2, %xmm2
        vsqrtpd         %xmm2, %xmm2

        /* cB = [c(i0+1), c(i0+2)] */
        vmulpd          %xmm5, %xmm3, %xmm3
        vmaxpd          %xmm12, %xmm1, %xmm1
        vdivpd          %xmm1, %xmm3, %xmm3
        vsqrtpd         %xmm3, %xmm3

        /* cMid = [c(i0), c(i0+1)] = [cA[1], cB[0]] */
        vshufpd         $1, %xmm3, %xmm2, %xmm0

        /* grad = |0.5*(p(i+1) - p(i-1))| */
        vsubpd          %xmm4, %xmm5, %xmm10            /* pHi - pLo                       */
        vmulpd          %xmm13, %xmm10, %xmm10
        vandpd          %xmm15, %xmm10, %xmm10

        /* div = 0.5*(u(i+1) - u(i-1)) */
        vsubpd          %xmm6, %xmm7, %xmm11            /* uHi - uLo                       */
        vmulpd          %xmm13, %xmm11, %xmm11

        /* 0.5 * pmin */
        vminpd          %xmm5, %xmm4, %xmm1
        vminpd          %xmm8, %xmm1, %xmm1
        vmulpd          %xmm13, %xmm1, %xmm1

        /* -(0.1 * cmin) */
        vminpd          %xmm2, %xmm0, %xmm4
        vminpd          %xmm3, %xmm4, %xmm4
        vmulpd          %xmm14, %xmm4, %xmm4
        vsubpd          %xmm4, %xmm9, %xmm4

        /* conditions; predicate 2 = LESS-THAN-OR-EQUAL, ordered */
        vcmppd          $2, %xmm10, %xmm1, %xmm1        /* 0.5*pmin <= grad     */
        vcmppd          $2, %xmm4, %xmm11, %xmm4        /* div <= -(0.1*cmin)   */
        vandpd          %xmm4, %xmm1, %xmm1
        vpsrlq          $63, %xmm1, %xmm1               /* all-ones mask -> 1   */
        vmovdqu         %xmm1, (%rdx)                   /* shock[i0], shock[i0+1] */

        add             $112, %rsi
        add             $16, %rdx
        dec             %rdi
        jnz             L_pair

L_tail:
        test            %r8, %r8
        jz              L_done

        /* rsi = q + 56*i (points at cell i-1),  i = n-1 */
        vmovsd          32(%rsi), %xmm1                 /* p(i-1) */
        vmovsd          88(%rsi), %xmm2                 /* p(i)   */
        vmovsd          144(%rsi), %xmm3                /* p(i+1) */
        vmovsd          8(%rsi), %xmm4                  /* u(i-1) */
        vmovsd          120(%rsi), %xmm5                /* u(i+1) */

        /* c(i-1) */
        vmovsd          40(%rsi), %xmm6
        vmulsd          %xmm1, %xmm6, %xmm6
        vmovsd          0(%rsi), %xmm7
        vmaxsd          %xmm12, %xmm7, %xmm7
        vdivsd          %xmm7, %xmm6, %xmm6
        vsqrtsd         %xmm6, %xmm6, %xmm6

        /* c(i) */
        vmovsd          96(%rsi), %xmm7
        vmulsd          %xmm2, %xmm7, %xmm7
        vmovsd          56(%rsi), %xmm0
        vmaxsd          %xmm12, %xmm0, %xmm0
        vdivsd          %xmm0, %xmm7, %xmm7
        vsqrtsd         %xmm7, %xmm7, %xmm7

        /* c(i+1) */
        vmovsd          152(%rsi), %xmm8
        vmulsd          %xmm3, %xmm8, %xmm8
        vmovsd          112(%rsi), %xmm0
        vmaxsd          %xmm12, %xmm0, %xmm0
        vdivsd          %xmm0, %xmm8, %xmm8
        vsqrtsd         %xmm8, %xmm8, %xmm8

        /* grad = |0.5*(p(i+1) - p(i-1))| */
        vsubsd          %xmm1, %xmm3, %xmm10
        vmulsd          %xmm13, %xmm10, %xmm10
        vandpd          %xmm15, %xmm10, %xmm10

        /* div = 0.5*(u(i+1) - u(i-1)) */
        vsubsd          %xmm4, %xmm5, %xmm11
        vmulsd          %xmm13, %xmm11, %xmm11

        /* 0.5 * pmin */
        vminsd          %xmm2, %xmm1, %xmm0
        vminsd          %xmm3, %xmm0, %xmm0
        vmulsd          %xmm13, %xmm0, %xmm0

        /* grad >= 0.5*pmin */
        vcomisd         %xmm0, %xmm10
        setae           %al

        /* -(0.1 * cmin) */
        vminsd          %xmm7, %xmm6, %xmm0
        vminsd          %xmm8, %xmm0, %xmm0
        vmulsd          %xmm14, %xmm0, %xmm0
        vsubsd          %xmm0, %xmm9, %xmm0

        /* -(0.1*cmin) >= div */
        vcomisd         %xmm11, %xmm0
        setae           %cl

        and             %cl, %al
        movzbl          %al, %eax
        movq            %rax, (%rdx)

L_done:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .balign 16
L_half:
        .double 0.5
L_tenth:
        .double 0.1
L_abs:
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
