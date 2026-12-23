/* spark_flattening: x86-64 (SysV), AVX2
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2, Q(i,v) = q[7*(i+3)+v]
 *           v: 0=DENS 1=VELX 2=VELY 3=VELZ 4=PRES 5=GAMC 6=RHOE
 *
 * flat[i] = min(1, f(i-1), f(i), f(i+1))  with f as in the reference C.
 *
 * Constant registers (broadcast):
 *   ymm15 = 1.0   ymm14 = 0.85-0.75   ymm13 = 0.85
 *   ymm12 = 0.75  ymm11 = abs mask    ymm10 = 1e-99   ymm9 = 0.0
 *   ymm8  = carried F vector (vector loop)
 * Scratch: ymm0-ymm7
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* ---------------------------------------------------------------- */
/* SF: scalar f(ii);  %rax = &Q(ii,DENS)  ->  result in xmm3        */
/* ---------------------------------------------------------------- */
        .macro  SF
        vmovsd    88(%rax), %xmm0            /* P(ii+1)            */
        vsubsd   -24(%rax), %xmm0, %xmm0     /* dp                 */
        vandpd    %xmm11, %xmm0, %xmm0       /* ad                 */
        vmovsd   144(%rax), %xmm1            /* P(ii+2)            */
        vsubsd   -80(%rax), %xmm1, %xmm1     /* dp2                */
        vandpd    %xmm11, %xmm1, %xmm1       /* ad2                */
        vmaxsd    %xmm10, %xmm1, %xmm1       /* den                */
        vdivsd    %xmm1, %xmm0, %xmm2        /* beta = ad/den      */
        vsubsd    %xmm2, %xmm13, %xmm2       /* 0.85 - beta        */
        vdivsd    %xmm14, %xmm2, %xmm3       /* f                  */
        vminsd    %xmm15, %xmm3, %xmm3       /* f<1?f:1            */
        vmaxsd    %xmm9,  %xmm3, %xmm3       /* f>0?f:0            */
        vmovsd    64(%rax), %xmm1            /* VELX(ii+1)         */
        vucomisd -48(%rax), %xmm1            /* vs VELX(ii-1)      */
        jae       1f
        vmovsd    40(%rax), %xmm2            /* GAMC(ii)           */
        vmulsd    32(%rax), %xmm2, %xmm2     /* *PRES(ii)          */
        vdivsd    %xmm2, %xmm0, %xmm0        /* z                  */
        vsubsd    %xmm0, %xmm12, %xmm0       /* 0.75 - z           */
        vaddsd    %xmm0, %xmm0, %xmm0        /* / 0.5              */
        vminsd    %xmm15, %xmm0, %xmm0       /* fz<1?fz:1          */
        vmaxsd    %xmm0,  %xmm3, %xmm3       /* f = f>fz?f:fz      */
        jmp       2f
1:      vmovapd   %xmm15, %xmm3              /* else f = 1.0       */
2:
        .endm

/* ---------------------------------------------------------------- */
/* VF: vector [f(k),f(k+1),f(k+2),f(k+3)];  %rax = &Q(k,DENS)      */
/*     result in ymm0 (needs -1 <= k <= n-3)                        */
/* ---------------------------------------------------------------- */
        .macro  VF
        /* pressures / gammas of cells k-2 .. k+1 */
        vmovupd  -80(%rax), %xmm1            /* P,G (k-2)          */
        vmovupd  -24(%rax), %xmm2            /* P,G (k-1)          */
        vmovupd   32(%rax), %xmm3            /* P,G (k)            */
        vmovupd   88(%rax), %xmm4            /* P,G (k+1)          */
        vunpcklpd %xmm2, %xmm1, %xmm5        /* [s0,s1]            */
        vunpcklpd %xmm4, %xmm3, %xmm6        /* [s2,s3]            */
        vunpckhpd %xmm4, %xmm3, %xmm7        /* [G(k),G(k+1)]      */
        vinsertf128 $1, %xmm6, %ymm5, %ymm5  /* PA = s0..s3        */
        /* pressures / gammas of cells k+2 .. k+5 */
        vmovupd  144(%rax), %xmm1            /* P,G (k+2)          */
        vmovupd  200(%rax), %xmm2            /* P,G (k+3)          */
        vmovupd  256(%rax), %xmm3            /* P,G (k+4)          */
        vmovupd  312(%rax), %xmm4            /* P,G (k+5)          */
        vunpcklpd %xmm2, %xmm1, %xmm6        /* [s4,s5]            */
        vunpckhpd %xmm2, %xmm1, %xmm0        /* [G(k+2),G(k+3)]    */
        vinsertf128 $1, %xmm0, %ymm7, %ymm7  /* G0                 */
        vunpcklpd %xmm4, %xmm3, %xmm0        /* [s6,s7]            */
        vinsertf128 $1, %xmm0, %ymm6, %ymm6  /* PB = s4..s7        */
        /* shifted pressure vectors */
        vperm2f128 $0x21, %ymm6, %ymm5, %ymm0 /* P0  = s2..s5      */
        vpalignr  $8, %ymm5, %ymm0, %ymm1    /* Pm1 = s1..s4       */
        vpalignr  $8, %ymm0, %ymm6, %ymm2    /* Pp1 = s3..s6       */
        vsubpd    %ymm1, %ymm2, %ymm1        /* dp                 */
        vsubpd    %ymm5, %ymm6, %ymm2        /* dp2 = PB - PA      */
        vandpd    %ymm11, %ymm1, %ymm1       /* ad                 */
        vandpd    %ymm11, %ymm2, %ymm2       /* ad2                */
        vmaxpd    %ymm10, %ymm2, %ymm2       /* den                */
        vdivpd    %ymm2, %ymm1, %ymm3        /* beta               */
        vsubpd    %ymm3, %ymm13, %ymm3       /* 0.85 - beta        */
        vdivpd    %ymm14, %ymm3, %ymm3       /* f                  */
        vminpd    %ymm15, %ymm3, %ymm3       /* f<1?f:1            */
        vmaxpd    %ymm9,  %ymm3, %ymm3       /* f>0?f:0            */
        vmulpd    %ymm7, %ymm0, %ymm4        /* GAMC*PRES          */
        vdivpd    %ymm4, %ymm1, %ymm4        /* z                  */
        vsubpd    %ymm4, %ymm12, %ymm4       /* 0.75 - z           */
        vaddpd    %ymm4, %ymm4, %ymm4        /* / 0.5              */
        vminpd    %ymm15, %ymm4, %ymm4       /* fz<1?fz:1          */
        vmaxpd    %ymm4,  %ymm3, %ymm4       /* f>fz?f:fz          */
        /* x-velocities of cells k-1 .. k+4 */
        vmovupd  -48(%rax), %xmm0
        vmovupd    8(%rax), %xmm1
        vmovupd   64(%rax), %xmm2
        vmovupd  120(%rax), %xmm5
        vmovupd  176(%rax), %xmm6
        vmovupd  232(%rax), %xmm7
        vunpcklpd %xmm1, %xmm0, %xmm0        /* [VX(k-1),VX(k)]    */
        vunpcklpd %xmm5, %xmm2, %xmm1        /* [VX(k+1),VX(k+2)]  */
        vunpcklpd %xmm7, %xmm6, %xmm2        /* [VX(k+3),VX(k+4)]  */
        vinsertf128 $1, %xmm1, %ymm0, %ymm0  /* Vm1                */
        vinsertf128 $1, %xmm2, %ymm1, %ymm1  /* Vp1                */
        vcmpltpd  %ymm0, %ymm1, %ymm2        /* Vp1 < Vm1 ?        */
        vblendvpd %ymm2, %ymm4, %ymm15, %ymm0
        .endm

/* ---------------------------------------------------------------- */
spark_flattening:
        testq   %rdi, %rdi
        jle     .Lret

        vmovapd .LCone(%rip), %ymm15
        vmovapd .LC085(%rip), %ymm13
        vmovapd .LC075(%rip), %ymm12
        vsubpd  %ymm12, %ymm13, %ymm14          /* 0.85 - 0.75 */
        vmovapd .LCabs(%rip), %ymm11
        vmovapd .LCeps(%rip), %ymm10
        vxorpd  %ymm9, %ymm9, %ymm9

        leaq    168(%rsi), %r8                  /* &Q(0,DENS) */
        xorl    %ecx, %ecx                      /* i = 0 */
        movq    %rdi, %r9
        subq    $6, %r9                         /* n - 6 */
        js      .Lscal                          /* n < 6: scalar only */

        leaq    -56(%r8), %rax                  /* k = -1 */
        VF
        vmovapd %ymm0, %ymm8                    /* A = F(-1..2) */
        leaq    168(%r8), %rax                  /* k = i+3 = 3 */

.Lvloop:
        VF                                      /* B = F(i+3..i+6) */
        vperm2f128 $0x21, %ymm0, %ymm8, %ymm1   /* Z = f(i+1..i+4) */
        vpalignr $8, %ymm8, %ymm1, %ymm2        /* Y = f(i..i+3)   */
        vminpd  %ymm8, %ymm2, %ymm3
        vminpd  %ymm1, %ymm3, %ymm3
        vminpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx,%rcx,8)
        vmovapd %ymm0, %ymm8
        addq    $4, %rcx
        addq    $224, %rax
        cmpq    %r9, %rcx
        jle     .Lvloop

.Lscal:
        cmpq    %rdi, %rcx
        jge     .Ldone
        leaq    -1(%rcx), %rax
        imulq   $56, %rax, %rax
        addq    %r8, %rax                       /* &Q(i-1,DENS) */
        SF
        vmovapd %xmm3, %xmm4                    /* f(i-1) */
        addq    $56, %rax
        SF
        vmovapd %xmm3, %xmm5                    /* f(i)   */
        addq    $56, %rax
.Lsloop:
        SF                                      /* f(i+1) */
        vmovapd %xmm15, %xmm6
        vminsd  %xmm4, %xmm6, %xmm6
        vminsd  %xmm5, %xmm6, %xmm6
        vminsd  %xmm3, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdx,%rcx,8)
        vmovapd %xmm5, %xmm4
        vmovapd %xmm3, %xmm5
        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lsloop

.Ldone:
        vzeroupper
.Lret:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  32
.LCone: .double 1.0, 1.0, 1.0, 1.0
        .align  32
.LC085: .double 0.85, 0.85, 0.85, 0.85
        .align  32
.LC075: .double 0.75, 0.75, 0.75, 0.75
        .align  32
.LCeps: .double 1e-99, 1e-99, 1e-99, 1e-99
        .align  32
.LCabs: .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
