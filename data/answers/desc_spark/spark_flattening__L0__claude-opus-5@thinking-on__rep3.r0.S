/* void spark_flattening(long n, const double *q, double *flat)
 * n -> %rdi, q -> %rsi, flat -> %rdx
 *
 * Q(i,v) = q[7*(i+3)+v];  cell stride = 56 bytes
 * With %rax = q + 56*(ii+3):
 *   Q(ii  ,PRES) =  32(%rax)   Q(ii  ,GAMC) =  40(%rax)
 *   Q(ii+1,PRES) =  88(%rax)   Q(ii-1,PRES) = -24(%rax)
 *   Q(ii+2,PRES) = 144(%rax)   Q(ii-2,PRES) = -80(%rax)
 *   Q(ii+1,VELX) =  64(%rax)   Q(ii-1,VELX) = -48(%rax)
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* Compute f(ii) for the cell pointed to by %rax; result in low half of %xmm0.
 * Clobbers %xmm0-%xmm3.  Constants:
 *   %xmm8  = [1.0, 1.0]
 *   %xmm9  = [0.85, 0.75]
 *   %xmm10 = [0.85-0.75, 0.75-0.25]
 *   %xmm11 = 1e-99
 *   %xmm12 = 0.0
 *   %xmm13 = [0x7fff...ffff, 0x7fff...ffff]   (abs mask)
 */
        .macro  COMPF
        vmovsd    88(%rax), %xmm1
        vsubsd    -24(%rax), %xmm1, %xmm1        /* dp  = P(ii+1)-P(ii-1) */
        vandpd    %xmm13, %xmm1, %xmm1           /* ad  = |dp|            */
        vmovsd    144(%rax), %xmm2
        vsubsd    -80(%rax), %xmm2, %xmm2        /* dp2 = P(ii+2)-P(ii-2) */
        vandpd    %xmm13, %xmm2, %xmm2           /* ad2 = |dp2|           */
        vmaxsd    %xmm11, %xmm2, %xmm2           /* denom = ad2>1e-99?ad2:1e-99 */
        vmovsd    40(%rax), %xmm3
        vmulsd    32(%rax), %xmm3, %xmm3         /* gamc*P                */
        vunpcklpd %xmm3, %xmm2, %xmm2            /* [denom, gamc*P]       */
        vmovddup  %xmm1, %xmm1                   /* [ad, ad]              */
        vdivpd    %xmm2, %xmm1, %xmm1            /* [beta, z]             */
        vsubpd    %xmm1, %xmm9, %xmm1            /* [0.85-beta, 0.75-z]   */
        vdivpd    %xmm10, %xmm1, %xmm1           /* [f_raw, fz_raw]       */
        vminpd    %xmm8, %xmm1, %xmm1            /* clamp both to <= 1.0  */
        vunpckhpd %xmm1, %xmm1, %xmm2            /* fz                    */
        vmaxsd    %xmm12, %xmm1, %xmm0           /* f = f>0.0 ? f : 0.0   */
        vmaxsd    %xmm2, %xmm0, %xmm0            /* f = f>fz ? f : fz     */
        vmovsd    64(%rax), %xmm3
        vcmpltsd  -48(%rax), %xmm3, %xmm3        /* VELX(ii+1) < VELX(ii-1) ? */
        vblendvpd %xmm3, %xmm0, %xmm8, %xmm0     /* else f = 1.0          */
        .endm

spark_flattening:
        test    %rdi, %rdi
        jle     .Ldone

        vmovapd .LC_one(%rip), %xmm8
        vmovapd .LC_num(%rip), %xmm9
        vmovapd .LC_den(%rip), %xmm10
        vmovsd  .LC_tiny(%rip), %xmm11
        vxorpd  %xmm12, %xmm12, %xmm12
        vmovapd .LC_abs(%rip), %xmm13

        /* f(-1) : %rax = q + 56*(-1+3) = q + 112 */
        lea     112(%rsi), %rax
        COMPF
        vmovapd %xmm0, %xmm14                    /* f(i-1) */

        /* f(0) */
        add     $56, %rax
        COMPF
        vmovapd %xmm0, %xmm15                    /* f(i)   */

        add     $56, %rax                        /* points at cell i+1 = 1 */
        mov     %rdi, %rcx

        .p2align 4
.Lloop:
        COMPF                                    /* %xmm0 = f(i+1) */
        vminsd  %xmm14, %xmm8, %xmm1             /* m = 1.0 < f(i-1) ? 1.0 : f(i-1) */
        vminsd  %xmm15, %xmm1, %xmm1             /* m = m   < f(i)   ? m   : f(i)   */
        vminsd  %xmm0, %xmm1, %xmm1              /* m = m   < f(i+1) ? m   : f(i+1) */
        vmovsd  %xmm1, (%rdx)
        vmovapd %xmm15, %xmm14                   /* slide the window */
        vmovapd %xmm0, %xmm15
        add     $8, %rdx
        add     $56, %rax
        dec     %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.LC_one:
        .quad   0x3ff0000000000000              /* 1.0 */
        .quad   0x3ff0000000000000
.LC_num:
        .quad   0x3feb333333333333              /* nearest double to 0.85 */
        .quad   0x3fe8000000000000              /* 0.75 */
.LC_den:
        .quad   0x3fb9999999999998              /* exactly 0.85 - 0.75 (as doubles) */
        .quad   0x3fe0000000000000              /* exactly 0.75 - 0.25 = 0.5 */
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_tiny:
        .double 1e-99
        .quad   0
        .section .note.GNU-stack,"",@progbits
