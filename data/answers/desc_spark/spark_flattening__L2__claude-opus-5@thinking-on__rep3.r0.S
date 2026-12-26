/* spark_flattening: flattening coefficients (SPARK / PPM-style)
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 * q layout: 7 doubles per cell, cells -3 .. n+2
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 eint
 * call-id: 026648
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* ---------------------------------------------------------------------------
 * FCOMP: compute f_j into %xmm0.
 *   on entry %rcx = &q[7*(j+3)]  (pointer to cell j's density)
 *   clobbers %xmm0,%xmm1,%xmm3,%xmm4
 *   constants: xmm8=eta, xmm10=|.|mask, xmm11=[1,1], xmm12=0,
 *              xmm13=[0.85,0.75], xmm14=[0.85-0.75, 0.5]
 * --------------------------------------------------------------------------*/
        .macro  FCOMP
        vmovsd    88(%rcx), %xmm0            /* p_{j+1}                     */
        vsubsd    -24(%rcx), %xmm0, %xmm0    /* p_{j+1} - p_{j-1}           */
        vandpd    %xmm10, %xmm0, %xmm0       /* dp = |.|                    */

        vmovsd    144(%rcx), %xmm1           /* p_{j+2}                     */
        vsubsd    -80(%rcx), %xmm1, %xmm1    /* p_{j+2} - p_{j-2}           */
        vandpd    %xmm10, %xmm1, %xmm1       /* |.|                         */
        vmaxsd    %xmm8, %xmm1, %xmm1        /* den = max(eta, |.|)         */

        vmovsd    32(%rcx), %xmm3            /* p_j                         */
        vmulsd    40(%rcx), %xmm3, %xmm3     /* gamma_j * p_j               */

        vunpcklpd %xmm3, %xmm1, %xmm1        /* [den, gamma*p]              */
        vmovddup  %xmm0, %xmm0               /* [dp, dp]                    */
        vdivpd    %xmm1, %xmm0, %xmm0        /* [b_j, Z_j]                  */

        vsubpd    %xmm0, %xmm13, %xmm0       /* [0.85-b, 0.75-Z]            */
        vdivpd    %xmm14, %xmm0, %xmm0       /* / [0.85-0.75, 0.75-0.25]    */
        vminpd    %xmm11, %xmm0, %xmm0       /* min(1, .)                   */
        vmaxpd    %xmm12, %xmm0, %xmm0       /* [a_j, max(0,t_j)]           */
        vunpckhpd %xmm0, %xmm0, %xmm1        /* t'                          */
        vmaxsd    %xmm0, %xmm1, %xmm0        /* f = max(a_j, t'_j)          */

        vmovsd    64(%rcx), %xmm4            /* u_{j+1}                     */
        vcmpsd    $5, -48(%rcx), %xmm4, %xmm4 /* NLT: !(u_{j+1} < u_{j-1})  */
        vandpd    %xmm11, %xmm4, %xmm4       /* 1.0 if "otherwise", else 0  */
        vmaxsd    %xmm4, %xmm0, %xmm0        /* f_j  (0 <= f <= 1)          */
        .endm

spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone                       /* defensive: nothing to do    */

        vmovapd .LCabs(%rip),  %xmm10        /* 0x7fff... x2                */
        vmovapd .LCone(%rip),  %xmm11        /* [1.0, 1.0]                  */
        vxorpd  %xmm12, %xmm12, %xmm12       /* [0.0, 0.0]                  */
        vmovapd .LCnum(%rip),  %xmm13        /* [0.85, 0.75]                */
        vmovapd .LCden(%rip),  %xmm14        /* [0.85-0.75, 0.5]            */
        vmovsd  .LCeta(%rip),  %xmm8         /* 1e-99                       */

        /* f_{-1} : cell -1 is at q + 56*(-1+3) = q + 112 */
        leaq    112(%rsi), %rcx
        FCOMP
        vmovapd %xmm0, %xmm6                 /* f_prev = f_{-1}             */

        /* f_0 */
        addq    $56, %rcx
        FCOMP
        vmovapd %xmm0, %xmm7                 /* f_cur = f_0                 */

        xorl    %eax, %eax                   /* i = 0                       */

        .p2align 4
.Lloop:
        addq    $56, %rcx                    /* -> cell i+1                 */
        FCOMP                                /* f_next = f_{i+1}            */

        vminsd  %xmm6, %xmm7, %xmm5          /* min(f_{i-1}, f_i)           */
        vminsd  %xmm5, %xmm0, %xmm5          /* min(., f_{i+1})             */
        vmovsd  %xmm5, (%rdx,%rax,8)         /* flat[i]                     */

        vmovapd %xmm7, %xmm6                 /* roll window                 */
        vmovapd %xmm0, %xmm7

        addq    $1, %rax
        cmpq    %rdi, %rax
        jne     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LCone:
        .double 1.0
        .double 1.0
.LCnum:
        .double 0.85
        .double 0.75
.LCden:
        .quad   0x3FB9999999999998      /* exact double value of 0.85-0.75 */
        .quad   0x3FE0000000000000      /* 0.75-0.25 = 0.5                 */
.LCeta:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits
