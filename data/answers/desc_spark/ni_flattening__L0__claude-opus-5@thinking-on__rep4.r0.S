/* ni_flattening: x86-64 (AVX2) implementation
 *
 *  void ni_flattening(long n, const double *q, double *flat)
 *      rdi = n, rsi = q, rdx = flat
 *
 *  q layout: 7 doubles per cell, cells -2 .. n+1
 *            value v of cell i is q[7*(i+2)+v]
 *            DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
 *
 *  Offsets (bytes) relative to the base of cell i (= q + 112 + 56*i):
 *      PRES(i+k) : 56*k + 32
 *      GAMC(i+k) : 56*k + 40
 *      VELX(i+k) : 56*k +  8
 */

        .section .rodata
        .align 32
.LCabs: .quad 0x7fffffffffffffff
.LCone: .double 1.0
.LCeps: .double 1e-99
.LC085: .double 0.85
.LC010: .double 0.10
.LC075: .double 0.75

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        .cfi_startproc

        movq    %rdi, %rcx                  /* rcx = remaining count          */
        testq   %rcx, %rcx
        jle     .Ldone
        leaq    112(%rsi), %rax             /* rax = &cell 0 (DENS of cell 0) */

        /* constants */
        vbroadcastsd .LCabs(%rip), %ymm8    /* abs mask        */
        vbroadcastsd .LCone(%rip), %ymm9    /* 1.0             */
        vbroadcastsd .LCeps(%rip), %ymm10   /* 1e-99           */
        vbroadcastsd .LC085(%rip), %ymm11   /* 0.85            */
        vbroadcastsd .LC010(%rip), %ymm12   /* 0.10            */
        vbroadcastsd .LC075(%rip), %ymm13   /* 0.75            */
        vxorpd  %ymm14, %ymm14, %ymm14      /* 0.0             */

        cmpq    $4, %rcx
        jl      .Ltail

/* ---------------- 4-wide main loop ---------------- */
.Lblock:
        /* A = ymm0 = { P(i-2), P(i-1), P(i), P(i+1) } */
        vmovsd  -80(%rax), %xmm0
        vmovhpd -24(%rax), %xmm0, %xmm0
        vmovsd   32(%rax), %xmm3
        vmovhpd  88(%rax), %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm0, %ymm0

        /* B = ymm1 = { P(i+2), P(i+3), P(i+4), P(i+5) } */
        vmovsd  144(%rax), %xmm1
        vmovhpd 200(%rax), %xmm1, %xmm1
        vmovsd  256(%rax), %xmm3
        vmovhpd 312(%rax), %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm1, %ymm1

        /* C = ymm2 = { P(i), P(i+1), P(i+2), P(i+3) }  == Q(i,PRES) vector */
        vperm2f128 $0x21, %ymm1, %ymm0, %ymm2

        /* Pm1 = ymm3 = { P(i-1), P(i), P(i+1), P(i+2) } */
        vshufpd $5, %ymm2, %ymm0, %ymm3
        /* P1  = ymm4 = { P(i+1), P(i+2), P(i+3), P(i+4) } */
        vshufpd $5, %ymm1, %ymm2, %ymm4

        /* dp = |P1 - Pm1| */
        vsubpd  %ymm3, %ymm4, %ymm5
        vandpd  %ymm8, %ymm5, %ymm5
        /* dp2 = |P2 - Pm2| */
        vsubpd  %ymm0, %ymm1, %ymm6
        vandpd  %ymm8, %ymm6, %ymm6

        /* b = dp / max(dp2, 1e-99) */
        vmaxpd  %ymm10, %ymm6, %ymm6
        vdivpd  %ymm6, %ymm5, %ymm7

        /* gamc vector -> ymm15 ; z = dp / (gamc * pres) */
        vmovsd   40(%rax), %xmm3
        vmovhpd  96(%rax), %xmm3, %xmm3
        vmovsd  152(%rax), %xmm4
        vmovhpd 208(%rax), %xmm4, %xmm4
        vinsertf128 $1, %xmm4, %ymm3, %ymm15
        vmulpd  %ymm2, %ymm15, %ymm15
        vdivpd  %ymm15, %ymm5, %ymm15       /* z */

        /* a = clamp((0.85 - b)/0.10, 0, 1) */
        vsubpd  %ymm7, %ymm11, %ymm7
        vdivpd  %ymm12, %ymm7, %ymm7
        vminpd  %ymm9, %ymm7, %ymm7
        vmaxpd  %ymm14, %ymm7, %ymm7

        /* fz = min((0.75 - z)/0.50, 1.0) ; /0.5 == *2 exactly */
        vsubpd  %ymm15, %ymm13, %ymm15
        vaddpd  %ymm15, %ymm15, %ymm15
        vminpd  %ymm9, %ymm15, %ymm15

        /* f = max(a, fz) */
        vmaxpd  %ymm15, %ymm7, %ymm7

        /* V0 = ymm0 = { VX(i) .. VX(i+3) } */
        vmovsd    8(%rax), %xmm0
        vmovhpd  64(%rax), %xmm0, %xmm0
        vmovsd  120(%rax), %xmm3
        vmovhpd 176(%rax), %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm0, %ymm0
        /* V1 = ymm1 = { VX(i+1) .. VX(i+4) } */
        vmovsd   64(%rax), %xmm1
        vmovhpd 120(%rax), %xmm1, %xmm1
        vmovsd  176(%rax), %xmm3
        vmovhpd 232(%rax), %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm1, %ymm1

        /* mask = (V1 < V0) ; res = mask ? f : 1.0 ; res = min(res, 1.0) */
        vcmpltpd %ymm0, %ymm1, %ymm0
        vblendvpd %ymm0, %ymm7, %ymm9, %ymm1
        vminpd  %ymm9, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)

        addq    $224, %rax                  /* 4 cells */
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lblock

.Ltail:
        testq   %rcx, %rcx
        jle     .Ldone

/* ---------------- scalar remainder ---------------- */
.Lscalar:
        vmovsd   88(%rax), %xmm0            /* P(i+1) */
        vsubsd  -24(%rax), %xmm0, %xmm0     /* - P(i-1) */
        vandpd  %xmm8, %xmm0, %xmm0         /* dp */

        vmovsd  144(%rax), %xmm1            /* P(i+2) */
        vsubsd  -80(%rax), %xmm1, %xmm1     /* - P(i-2) */
        vandpd  %xmm8, %xmm1, %xmm1         /* dp2 */

        vmaxsd  %xmm10, %xmm1, %xmm1        /* max(dp2, 1e-99) */
        vdivsd  %xmm1, %xmm0, %xmm2         /* b */

        vmovsd   40(%rax), %xmm3            /* gamc */
        vmulsd   32(%rax), %xmm3, %xmm3     /* gamc * pres */
        vdivsd  %xmm3, %xmm0, %xmm3         /* z */

        vsubsd  %xmm2, %xmm11, %xmm2        /* 0.85 - b */
        vdivsd  %xmm12, %xmm2, %xmm2        /* / 0.10 */
        vminsd  %xmm9, %xmm2, %xmm2
        vmaxsd  %xmm14, %xmm2, %xmm2        /* a */

        vsubsd  %xmm3, %xmm13, %xmm3        /* 0.75 - z */
        vaddsd  %xmm3, %xmm3, %xmm3         /* / 0.50 */
        vminsd  %xmm9, %xmm3, %xmm3         /* fz */

        vmaxsd  %xmm3, %xmm2, %xmm2         /* f = max(a, fz) */

        vmovsd   64(%rax), %xmm4            /* VX(i+1) */
        vmovsd    8(%rax), %xmm5            /* VX(i)   */
        vcmpltsd %xmm5, %xmm4, %xmm4        /* VX(i+1) < VX(i) */
        vblendvpd %xmm4, %xmm2, %xmm9, %xmm2
        vminsd  %xmm9, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)

        addq    $56, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret
        .cfi_endproc
        .size   ni_flattening, .-ni_flattening
        .section .note.GNU-stack,"",@progbits
