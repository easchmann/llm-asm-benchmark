/* void ni_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cell i at q[7*(i+2)+v]
 *   DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* Load constants */
        vmovsd  .LC_tiny(%rip),  %xmm8      /* 1e-99 */
        vmovsd  .LC_one(%rip),   %xmm9      /* 1.0   */
        vmovsd  .LC_p85(%rip),   %xmm10     /* 0.85  */
        vmovsd  .LC_inv10(%rip), %xmm11     /* 10.0  (1/0.10) */
        vmovsd  .LC_p75(%rip),   %xmm12     /* 0.75  */
        vmovsd  .LC_inv50(%rip), %xmm13     /* 2.0   (1/0.50) */
        vxorpd  %xmm14, %xmm14, %xmm14      /* 0.0   */
        vmovapd .LC_absmask(%rip), %xmm15   /* abs mask */

        /* rsi -> &Q(0,0) = q + 7*2 doubles = q + 112 bytes */
        addq    $112, %rsi

        xorq    %rcx, %rcx                  /* i = 0 */

        /* Byte offsets relative to &Q(i,0):
         *   Q(i,PRES)      :  32
         *   Q(i,GAMC)      :  40
         *   Q(i,VELX)      :   8
         *   Q(i+1,PRES)    :  56+32 = 88
         *   Q(i-1,PRES)    : -56+32 = -24
         *   Q(i+2,PRES)    : 112+32 = 144
         *   Q(i-2,PRES)    :-112+32 = -80
         *   Q(i+1,VELX)    :  56+8  = 64
         */
.Lloop:
        /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
        vmovsd  88(%rsi), %xmm0
        vsubsd  -24(%rsi), %xmm0, %xmm0
        vandpd  %xmm15, %xmm0, %xmm0        /* dp */

        /* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| */
        vmovsd  144(%rsi), %xmm1
        vsubsd  -80(%rsi), %xmm1, %xmm1
        vandpd  %xmm15, %xmm1, %xmm1        /* dp2 */

        /* denom = max(dp2, 1e-99) ; maxsd(a,b) returns b if either NaN-ish,
           but values here are finite; use vmaxsd with 1e-99 as first src so
           result is dp2 when dp2 > 1e-99 */
        vmaxsd  %xmm8, %xmm1, %xmm1

        /* b = dp / denom */
        vdivsd  %xmm1, %xmm0, %xmm2         /* b */

        /* z = dp / (Q(i,GAMC) * Q(i,PRES)) */
        vmovsd  40(%rsi), %xmm3
        vmulsd  32(%rsi), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3         /* z */

        /* a = clamp((0.85 - b) * 10, 0, 1) */
        vsubsd  %xmm2, %xmm10, %xmm4        /* 0.85 - b */
        vmulsd  %xmm11, %xmm4, %xmm4        /* /0.10 */
        vminsd  %xmm9,  %xmm4, %xmm4        /* min(a, 1.0) */
        vmaxsd  %xmm14, %xmm4, %xmm4        /* max(a, 0.0) */

        /* f = 1.0 */
        vmovapd %xmm9, %xmm5

        /* if (Q(i+1,VELX) < Q(i,VELX)) */
        vmovsd  64(%rsi), %xmm6             /* Q(i+1,VELX) */
        vmovsd  8(%rsi),  %xmm7             /* Q(i,VELX)   */
        vcomisd %xmm6, %xmm7                /* compare Q(i,VELX) vs Q(i+1,VELX) */
        jbe     .Lstore                     /* not (Q(i+1) < Q(i)) */

        /* fz = min((0.75 - z) / 0.50, 1.0) */
        vsubsd  %xmm3, %xmm12, %xmm5        /* 0.75 - z */
        vmulsd  %xmm13, %xmm5, %xmm5        /* /0.50 */
        vminsd  %xmm9,  %xmm5, %xmm5        /* min(fz, 1.0) */
        /* f = max(a, fz) */
        vmaxsd  %xmm4, %xmm5, %xmm5

.Lstore:
        /* flat[i] = min(f, 1.0) */
        vminsd  %xmm9, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdx,%rcx,8)

        addq    $56, %rsi                   /* next cell: 7 doubles */
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        vzeroupper
        ret

        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  16
.LC_absmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LC_one:
        .double 1.0
.LC_tiny:
        .double 1e-99
.LC_p85:
        .double 0.85
.LC_inv10:
        .double 10.0
.LC_p75:
        .double 0.75
.LC_inv50:
        .double 2.0
