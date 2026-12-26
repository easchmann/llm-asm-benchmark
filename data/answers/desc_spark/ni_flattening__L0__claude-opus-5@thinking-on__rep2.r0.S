/* ni_flattening: PPM-style flattening coefficient, x86-64 / AVX2
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -2 .. n+1, Q(i,v) = q[7*(i+2)+v]
 *   v: 0 DENS, 1 VELX, 2 VELY, 3 VELZ, 4 PRES, 5 GAMC, 6 RHOE
 *
 * Byte offsets relative to a pointer p = q + 112 + 56*i (cell i):
 *   PRES(i+k) : 32 + 56*k   -> -80,-24, 32, 88,144,200,256,312
 *   GAMC(i+k) : 40 + 56*k   ->  40, 96,152,208
 *   VELX(i+k) :  8 + 56*k   ->   8, 64,120,176,232
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
        .p2align 4
ni_flattening:
        testq   %rdi, %rdi
        jle     .Lret

        leaq    112(%rsi), %rax             /* p -> cell 0            */
        movq    %rdi, %r8                   /* remaining cells        */

        /* ---- constants ---------------------------------------- */
        vbroadcastsd .Labsmask(%rip), %ymm1 /* 0x7fffffffffffffff    */
        vbroadcastsd .Lone(%rip),     %ymm2 /* 1.0                   */
        vbroadcastsd .Leps(%rip),     %ymm3 /* 1e-99                 */
        vbroadcastsd .Lc85(%rip),     %ymm4 /* 0.85                  */
        vbroadcastsd .Lc75(%rip),     %ymm5 /* 0.75                  */
        vbroadcastsd .Lc10(%rip),     %ymm6 /* 0.10                  */
        vxorpd  %ymm7, %ymm7, %ymm7         /* 0.0                   */

        cmpq    $4, %r8
        jl      .Ltail

/* ============================ 4-wide loop ======================== */
        .p2align 4
.Lloop4:
        /* A = { P(i-2), P(i-1), P(i), P(i+1) }  (= pm2) */
        vmovsd  -80(%rax), %xmm8
        vmovhpd -24(%rax), %xmm8, %xmm8
        vmovsd   32(%rax), %xmm9
        vmovhpd  88(%rax), %xmm9, %xmm9
        vinsertf128 $1, %xmm9, %ymm8, %ymm8

        /* B = { P(i+2), P(i+3), P(i+4), P(i+5) }  (= pp2) */
        vmovsd  144(%rax), %xmm9
        vmovhpd 200(%rax), %xmm9, %xmm9
        vmovsd  256(%rax), %xmm10
        vmovhpd 312(%rax), %xmm10, %xmm10
        vinsertf128 $1, %xmm10, %ymm9, %ymm9

        /* shifted windows of the 8-element pressure sequence */
        vperm2f128 $0x21, %ymm9,  %ymm8,  %ymm10   /* P(i  ..i+3) pres */
        vshufpd    $0x5,  %ymm10, %ymm8,  %ymm11   /* P(i-1..i+2) pm1  */
        vshufpd    $0x5,  %ymm9,  %ymm10, %ymm12   /* P(i+1..i+4) pp1  */

        /* dp = |pp1 - pm1| */
        vsubpd  %ymm11, %ymm12, %ymm13
        vandpd  %ymm1,  %ymm13, %ymm13
        /* dp2 = |pp2 - pm2| ; den = max(dp2, 1e-99) */
        vsubpd  %ymm8,  %ymm9,  %ymm14
        vandpd  %ymm1,  %ymm14, %ymm14
        vmaxpd  %ymm3,  %ymm14, %ymm14
        /* b = dp / den */
        vdivpd  %ymm14, %ymm13, %ymm15

        /* G = { GAMC(i) .. GAMC(i+3) } */
        vmovsd   40(%rax), %xmm0
        vmovhpd  96(%rax), %xmm0, %xmm0
        vmovsd  152(%rax), %xmm8
        vmovhpd 208(%rax), %xmm8, %xmm8
        vinsertf128 $1, %xmm8, %ymm0, %ymm0

        /* z = dp / (gamc * pres) */
        vmulpd  %ymm10, %ymm0,  %ymm0
        vdivpd  %ymm0,  %ymm13, %ymm0

        /* a = clamp((0.85 - b)/0.10, 0, 1) */
        vsubpd  %ymm15, %ymm4,  %ymm15
        vdivpd  %ymm6,  %ymm15, %ymm15
        vminpd  %ymm2,  %ymm15, %ymm15
        vmaxpd  %ymm7,  %ymm15, %ymm15

        /* fz = min((0.75 - z)/0.50, 1)   ( /0.5 == *2, exact ) */
        vsubpd  %ymm0,  %ymm5,  %ymm0
        vaddpd  %ymm0,  %ymm0,  %ymm0
        vminpd  %ymm2,  %ymm0,  %ymm0
        /* f = max(a, fz) */
        vmaxpd  %ymm0,  %ymm15, %ymm15

        /* vx0 = VELX(i..i+3), vx1 = VELX(i+1..i+4) */
        vmovsd    8(%rax), %xmm11
        vmovhpd  64(%rax), %xmm11, %xmm11
        vmovsd  120(%rax), %xmm12
        vmovhpd 176(%rax), %xmm12, %xmm12
        vinsertf128 $1, %xmm12, %ymm11, %ymm11
        vmovsd  232(%rax), %xmm13
        vperm2f128 $0x21, %ymm13, %ymm11, %ymm14
        vshufpd    $0x5,  %ymm14, %ymm11, %ymm12

        /* flat = (vx1 < vx0) ? f : 1.0        (f <= 1 already) */
        vcmppd  $1, %ymm11, %ymm12, %ymm12
        vblendvpd %ymm12, %ymm15, %ymm2, %ymm15
        vmovupd %ymm15, (%rdx)

        addq    $224, %rax
        addq    $32,  %rdx
        subq    $4,   %r8
        cmpq    $4,   %r8
        jge     .Lloop4

/* ============================ scalar tail ======================== */
.Ltail:
        testq   %r8, %r8
        jle     .Lout
        .p2align 4
.Lloop1:
        /* dp = |P(i+1) - P(i-1)| */
        vmovsd   88(%rax), %xmm8
        vsubsd  -24(%rax), %xmm8, %xmm8
        vandpd  %xmm1, %xmm8, %xmm8
        /* dp2 = |P(i+2) - P(i-2)| ; den = max(dp2, 1e-99) */
        vmovsd  144(%rax), %xmm9
        vsubsd  -80(%rax), %xmm9, %xmm9
        vandpd  %xmm1, %xmm9, %xmm9
        vmaxsd  %xmm3, %xmm9, %xmm9
        /* b = dp/den */
        vdivsd  %xmm9, %xmm8, %xmm10
        /* z = dp/(gamc*pres) */
        vmovsd   40(%rax), %xmm11
        vmulsd   32(%rax), %xmm11, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm11
        /* a = clamp((0.85-b)/0.10, 0, 1) */
        vsubsd  %xmm10, %xmm4, %xmm10
        vdivsd  %xmm6,  %xmm10, %xmm10
        vminsd  %xmm2,  %xmm10, %xmm10
        vmaxsd  %xmm7,  %xmm10, %xmm10
        /* fz = min((0.75-z)*2, 1) ; f = max(a, fz) */
        vsubsd  %xmm11, %xmm5, %xmm11
        vaddsd  %xmm11, %xmm11, %xmm11
        vminsd  %xmm2,  %xmm11, %xmm11
        vmaxsd  %xmm11, %xmm10, %xmm10
        /* select on VELX(i+1) < VELX(i) */
        vmovsd  64(%rax), %xmm12
        vcmpltsd 8(%rax), %xmm12, %xmm12
        vblendvpd %xmm12, %xmm10, %xmm2, %xmm10
        vmovsd  %xmm10, (%rdx)

        addq    $56, %rax
        addq    $8,  %rdx
        decq    %r8
        jnz     .Lloop1

.Lout:
        vzeroupper
.Lret:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 3
.Labsmask:
        .quad   0x7fffffffffffffff
.Lone:
        .double 1.0
.Leps:
        .double 1e-99
.Lc85:
        .double 0.85
.Lc75:
        .double 0.75
.Lc10:
        .double 0.1

        .section .note.GNU-stack,"",@progbits
