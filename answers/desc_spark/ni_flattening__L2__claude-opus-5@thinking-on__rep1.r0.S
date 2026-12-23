/* call-id: 096614 */
/* void ni_flattening(long n, const double *q, double *flat) */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

/* ---- register use ----------------------------------------------------
   rdi = n
   rsi = q
   rdx = flat
   r8  = pointer to cell i   ( q + 112 + 56*i )
   r9  = pointer to flat[i]
   rax = loop counter

   ymm15 = |x| mask              ymm14 = eta = 1e-99
   ymm13 = 0.85                  ymm12 = (0.85 - 0.75)  (exact double diff)
   ymm11 = 0.75                  ymm10 = 2.0   ( = 1/(0.75-0.25) )
   ymm9  = 1.0                   ymm8  = 0.0
   --------------------------------------------------------------------- */

ni_flattening:
        test    %rdi, %rdi
        jle     .Lret0

        lea     112(%rsi), %r8          /* base of cell 0 */
        mov     %rdx, %r9

        vbroadcastsd    .Labsmask(%rip), %ymm15
        vbroadcastsd    .Leta(%rip),     %ymm14
        vbroadcastsd    .Lc085(%rip),    %ymm13
        vbroadcastsd    .Lcden(%rip),    %ymm12
        vbroadcastsd    .Lc075(%rip),    %ymm11
        vbroadcastsd    .Ltwo(%rip),     %ymm10
        vbroadcastsd    .Lone(%rip),     %ymm9
        vxorpd          %xmm8, %xmm8, %xmm8

        mov     %rdi, %rax
        and     $-4, %rax
        jz      .Ltail

/* ======================= 4 cells per iteration ======================= */
.Lvloop:
        /* A = ( p_{i-2}, p_{i-1}, p_i , p_{i+1} ) */
        vmovsd          -80(%r8), %xmm0
        vmovhpd         -24(%r8), %xmm0, %xmm0
        vmovsd           32(%r8), %xmm2
        vmovhpd          88(%r8), %xmm2, %xmm2
        vinsertf128     $1, %xmm2, %ymm0, %ymm0

        /* B = ( p_{i+2}, p_{i+3}, p_{i+4}, p_{i+5} ) */
        vmovsd          144(%r8), %xmm1
        vmovhpd         200(%r8), %xmm1, %xmm1
        vmovsd          256(%r8), %xmm2
        vmovhpd         312(%r8), %xmm2, %xmm2
        vinsertf128     $1, %xmm2, %ymm1, %ymm1

        /* sliding windows over the pressure sequence */
        vperm2f128      $0x21, %ymm1, %ymm0, %ymm2   /* W2: p_{i+k}      */
        vshufpd         $0x5,  %ymm2, %ymm0, %ymm3   /* W1: p_{i+k-1}    */
        vshufpd         $0x5,  %ymm1, %ymm2, %ymm4   /* W3: p_{i+k+1}    */

        /* dp = |p_{i+1} - p_{i-1}| */
        vsubpd          %ymm3, %ymm4, %ymm5
        vandpd          %ymm15, %ymm5, %ymm5

        /* den = max(eta, |p_{i+2} - p_{i-2}|) */
        vsubpd          %ymm0, %ymm1, %ymm6
        vandpd          %ymm15, %ymm6, %ymm6
        vmaxpd          %ymm14, %ymm6, %ymm6

        /* b = dp/den */
        vdivpd          %ymm6, %ymm5, %ymm7

        /* G = ( gamma_i .. gamma_{i+3} ) */
        vmovsd           40(%r8), %xmm0
        vmovhpd          96(%r8), %xmm0, %xmm0
        vmovsd          152(%r8), %xmm1
        vmovhpd         208(%r8), %xmm1, %xmm1
        vinsertf128     $1, %xmm1, %ymm0, %ymm0

        /* Z = dp/(gamma_i * p_i) */
        vmulpd          %ymm2, %ymm0, %ymm0
        vdivpd          %ymm0, %ymm5, %ymm0

        /* a = max(0, min(1, (0.85 - b)/(0.85-0.75))) */
        vsubpd          %ymm7, %ymm13, %ymm7
        vdivpd          %ymm12, %ymm7, %ymm7
        vminpd          %ymm9,  %ymm7, %ymm7
        vmaxpd          %ymm8,  %ymm7, %ymm7

        /* fval = max(a, min(1, (0.75 - Z)/(0.75-0.25))) */
        vsubpd          %ymm0, %ymm11, %ymm0
        vmulpd          %ymm10, %ymm0, %ymm0
        vminpd          %ymm9,  %ymm0, %ymm0
        vmaxpd          %ymm7,  %ymm0, %ymm0

        /* U0 = ( u_i .. u_{i+3} ),  U1 = ( u_{i+1} .. u_{i+4} ) */
        vmovsd            8(%r8), %xmm1
        vmovhpd          64(%r8), %xmm1, %xmm1
        vmovsd          120(%r8), %xmm2
        vmovhpd         176(%r8), %xmm2, %xmm2
        vinsertf128     $1, %xmm2, %ymm1, %ymm1
        vmovsd          232(%r8), %xmm2
        vperm2f128      $0x21, %ymm2, %ymm1, %ymm3
        vshufpd         $0x5,  %ymm3, %ymm1, %ymm3

        /* flat = (u_{i+1} < u_i) ? fval : 1.0 */
        vcmpltpd        %ymm1, %ymm3, %ymm3
        vblendvpd       %ymm3, %ymm0, %ymm9, %ymm0
        vmovupd         %ymm0, (%r9)

        add     $224, %r8
        add     $32,  %r9
        sub     $4,   %rax
        jnz     .Lvloop

/* ============================== tail ================================= */
.Ltail:
        mov     %rdi, %rax
        and     $3, %rax
        jz      .Lret

.Lsloop:
        /* dp */
        vmovsd   88(%r8), %xmm0
        vsubsd  -24(%r8), %xmm0, %xmm0
        vandpd  %xmm15, %xmm0, %xmm0

        /* den */
        vmovsd  144(%r8), %xmm1
        vsubsd  -80(%r8), %xmm1, %xmm1
        vandpd  %xmm15, %xmm1, %xmm1
        vmaxsd  %xmm14, %xmm1, %xmm1

        /* b */
        vdivsd  %xmm1, %xmm0, %xmm2

        /* Z */
        vmovsd  40(%r8), %xmm3
        vmulsd  32(%r8), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3

        /* a */
        vsubsd  %xmm2, %xmm13, %xmm2
        vdivsd  %xmm12, %xmm2, %xmm2
        vminsd  %xmm9,  %xmm2, %xmm2
        vmaxsd  %xmm8,  %xmm2, %xmm2

        /* fval */
        vsubsd  %xmm3, %xmm11, %xmm3
        vmulsd  %xmm10, %xmm3, %xmm3
        vminsd  %xmm9,  %xmm3, %xmm3
        vmaxsd  %xmm2,  %xmm3, %xmm3

        /* select */
        vmovsd   64(%r8), %xmm4
        vcmpltsd  8(%r8), %xmm4, %xmm4
        vblendvpd %xmm4, %xmm3, %xmm9, %xmm3
        vmovsd  %xmm3, (%r9)

        add     $56, %r8
        add     $8,  %r9
        dec     %rax
        jnz     .Lsloop

.Lret:
        vzeroupper
.Lret0:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  8
.Labsmask:
        .quad   0x7fffffffffffffff
.Leta:
        .double 1e-99
.Lc085:
        .quad   0x3feb333333333333      /* 0.85                        */
.Lcden:
        .quad   0x3fb9999999999998      /* fl(0.85) - 0.75  (exact)    */
.Lc075:
        .double 0.75
.Ltwo:
        .double 2.0                     /* 1/(0.75-0.25), exact        */
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
